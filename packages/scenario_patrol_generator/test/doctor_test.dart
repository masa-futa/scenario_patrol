import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/src/cli/doctor.dart';
import 'package:scenario_patrol_generator/src/config/config.dart';
import 'package:scenario_patrol_generator/src/model/model.dart' as model;
import 'package:scenario_patrol_generator/src/validator/diagnostic.dart';
import 'package:scenario_patrol_generator/src/version.dart';
import 'package:test/test.dart';

/// A project with every check passing; tests break one thing at a time.
class _Project {
  _Project() : dir = Directory.systemTemp.createTempSync('sp_doctor_') {
    write('pubspec.yaml', _pubspec);
    write('scenario_patrol.yaml', 'messages:\n  locale: en\n');
    package('scenario_patrol', generatorVersion);
    package('scenario_patrol_generator', generatorVersion);
    package('patrol', '4.12.0');
    write('android/app/build.gradle.kts', _gradle);
    write(
      'android/app/src/androidTest/java/com/example/shop/MainActivityTest.java',
      _mainActivityTest,
    );
    write('ios/Runner.xcodeproj/project.pbxproj', _pbxproj);
    write('ios/RunnerUITests/RunnerUITests.m', _runnerUiTests);
    write('ios/Podfile', _podfile);
    write('patrol_test/launch.dart', _launch);
    write('.vscode/settings.json', _vscode);
    write('.scenario_patrol/schema.json', '{}');
    write('.gitignore', '/patrol_test/generated/\n/.scenario_patrol/\n');
  }

  final Directory dir;
  final _packages = <String, String>{};

  String get root => dir.path;

  void write(String path, String content) {
    File(p.join(root, path))
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  void delete(String path) {
    final type = FileSystemEntity.typeSync(p.join(root, path));
    if (type == FileSystemEntityType.directory) {
      Directory(p.join(root, path)).deleteSync(recursive: true);
    } else if (type != FileSystemEntityType.notFound) {
      File(p.join(root, path)).deleteSync();
    }
  }

  /// Adds a resolved package at [version] to the package config.
  void package(String name, String version) {
    write('pkgs/$name/pubspec.yaml', 'name: $name\nversion: $version\n');
    _packages[name] = '../pkgs/$name';
    _writePackageConfig();
  }

  void removePackage(String name) {
    _packages.remove(name);
    _writePackageConfig();
  }

  void _writePackageConfig() {
    write(
      '.dart_tool/package_config.json',
      jsonEncode({
        'configVersion': 2,
        'packages': [
          for (final MapEntry(:key, :value) in _packages.entries)
            {'name': key, 'rootUri': value, 'packageUri': 'lib/'},
        ],
      }),
    );
  }

  Future<DoctorReport> run({
    PatrolCliInfo cli = const PatrolCliInfo.found('4.10.0'),
    String locale = 'en',
  }) => runDoctor(root, messagesLocale: locale, patrolCli: () async => cli);

  void dispose() => dir.deleteSync(recursive: true);
}

const _pubspec = '''
name: shop
dev_dependencies:
  patrol: ">=4.10.0 <6.0.0"
  scenario_patrol: ^0.3.0-dev.1
patrol:
  app_name: Shop
  android:
    package_name: com.example.shop
  ios:
    bundle_id: com.example.shop
''';

const _gradle = '''
android {
    namespace = "com.example.shop"
    defaultConfig {
        applicationId = "com.example.shop"
        testInstrumentationRunner = "pl.leancode.patrol.PatrolJUnitRunner"
        testInstrumentationRunnerArguments["clearPackageData"] = "true"
    }
    testOptions {
        execution = "ANDROIDX_TEST_ORCHESTRATOR"
    }
}
dependencies {
    androidTestUtil("androidx.test:orchestrator:1.5.1")
}
''';

const _mainActivityTest = '''
package com.example.shop;

import androidx.test.platform.app.InstrumentationRegistry;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.Parameterized;
import org.junit.runners.Parameterized.Parameters;
import pl.leancode.patrol.PatrolJUnitRunner;

@RunWith(Parameterized.class)
public class MainActivityTest {
    @Parameters(name = "{0}")
    public static Object[] testCases() {
        PatrolJUnitRunner instrumentation = (PatrolJUnitRunner) InstrumentationRegistry.getInstrumentation();
        instrumentation.setUp(MainActivity.class);
        instrumentation.waitForPatrolAppService();
        return instrumentation.listDartTests();
    }

    public MainActivityTest(String dartTestName) {
        this.dartTestName = dartTestName;
    }

    private final String dartTestName;

    @Test
    public void runDartTest() {
        PatrolJUnitRunner instrumentation = (PatrolJUnitRunner) InstrumentationRegistry.getInstrumentation();
        instrumentation.runDartTest(dartTestName);
    }
}
''';

const _pbxproj = '''
/* Begin PBXNativeTarget section */
		97C146ED1CF9000F007C117D /* Runner */ = {
			isa = PBXNativeTarget;
		};
		779D2E1CC19F25BE78AE6E21 /* RunnerUITests */ = {
			isa = PBXNativeTarget;
		};
/* End PBXNativeTarget section */
				PRODUCT_BUNDLE_IDENTIFIER = com.example.shop;
				PRODUCT_BUNDLE_IDENTIFIER = com.example.shop.RunnerUITests;
''';

const _runnerUiTests = '''
@import XCTest;
@import patrol;
@import ObjectiveC.runtime;

PATROL_INTEGRATION_TEST_IOS_RUNNER(RunnerUITests)
''';

const _podfile = '''
target 'Runner' do
  use_frameworks!
  target 'RunnerUITests' do
    inherit! :complete
  end
end
''';

const _launch = r'''
import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';

@ScenarioLaunch()
Future<void> launchApp(PatrolIntegrationTester $, LaunchContext ctx) async {
  await $.pumpWidgetAndSettle(ctx.wrap(const MyApp()));
}
''';

const _vscode = '''
{
  // VS Code allows comments here.
  "yaml.schemas": {
    ".scenario_patrol/schema.json": ["e2e/scenarios/**/*.yaml"]
  }
}
''';

const _preset = r'''
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';

/// Signed in.
@ScenarioPreset('signed_in')
Future<void> signedIn(PresetContext ctx) async {}
''';

void main() {
  late _Project project;
  setUp(() => project = _Project());
  tearDown(() => project.dispose());

  /// Findings at [level] whose message contains [text].
  Matcher has(DoctorLevel level, String text) => predicate<DoctorReport>(
    (r) => r.findings.any((f) => f.level == level && f.message.contains(text)),
    'a $level finding containing "$text"',
  );

  List<String> problems(DoctorReport report) => [
    for (final f in report.findings)
      if (f.level == DoctorLevel.error || f.level == DoctorLevel.warning)
        f.message,
  ];

  test('a complete project passes every check', () async {
    final report = await project.run();
    expect(problems(report), isEmpty);
    expect(report.hasErrors, isFalse);
    expect(report, has(DoctorLevel.ok, 'patrol 4.12.0'));
    expect(report, has(DoctorLevel.ok, 'patrol_cli 4.10.0'));
    expect(report, has(DoctorLevel.ok, 'RunnerUITests target'));
    expect(report, has(DoctorLevel.ok, 'launchApp'));
  });

  group('robustness', () {
    test('an empty folder is reported, not a crash', () async {
      final empty = Directory.systemTemp.createTempSync('sp_doctor_empty_');
      addTearDown(() => empty.deleteSync(recursive: true));
      final report = await runDoctor(
        empty.path,
        messagesLocale: 'en',
        patrolCli: () async => const PatrolCliInfo.notFound(),
      );
      expect(report.hasErrors, isTrue);
      expect(report, has(DoctorLevel.error, 'no pubspec.yaml'));
      expect(report, has(DoctorLevel.info, 'no android/'));
    });

    test('a file that cannot be read is an error, not a crash', () async {
      if (Platform.isWindows) {
        markTestSkipped('file permissions differ on Windows');
        return;
      }
      final gradle = p.join(project.root, 'android/app/build.gradle.kts');
      await Process.run('chmod', ['000', gradle]);
      addTearDown(() => Process.runSync('chmod', ['644', gradle]));
      try {
        File(gradle).readAsStringSync();
        // root (or a user with CAP_DAC_OVERRIDE) still reads it.
        markTestSkipped('the file is still readable for this user');
        return;
      } on FileSystemException {
        // Expected.
      }
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'Could not read'));
    });

    test('unreadable editor settings and Podfile are warnings', () async {
      if (Platform.isWindows) {
        markTestSkipped('file permissions differ on Windows');
        return;
      }
      final files = [
        p.join(project.root, '.vscode/settings.json'),
        p.join(project.root, 'ios/Podfile'),
      ];
      for (final file in files) {
        Process.runSync('chmod', ['000', file]);
        addTearDown(() => Process.runSync('chmod', ['644', file]));
      }
      try {
        File(files.first).readAsStringSync();
        markTestSkipped('the file is still readable for this user');
        return;
      } on FileSystemException {
        // Expected.
      }
      final report = await project.run();
      expect(report.hasErrors, isFalse);
      expect(report, has(DoctorLevel.warning, '.vscode/settings.json'));
      expect(report, has(DoctorLevel.warning, 'ios/Podfile'));
    });

    test('a scenario folder that cannot be listed is a warning', () async {
      if (Platform.isWindows) {
        markTestSkipped('file permissions differ on Windows');
        return;
      }
      project
        ..write('pubspec.yaml', '$_pubspec  test_file_suffix: _patrol.dart\n')
        ..write('e2e/scenarios/login.yaml', 'feature: Login\n')
        ..write('e2e/scenarios/locked/a.yaml', 'feature: A\n');
      final locked = p.join(project.root, 'e2e/scenarios/locked');
      await Process.run('chmod', ['000', locked]);
      addTearDown(() => Process.runSync('chmod', ['755', locked]));
      try {
        Directory(locked).listSync();
        markTestSkipped('running with permission to read anything');
        return;
      } on FileSystemException {
        // Expected.
      }
      final report = await project.run();
      final unlisted = report.findings
          .where((f) => f.message.contains('Could not list the scenario'))
          .toList();
      // Said once, and the suffix is not compared with a guess.
      expect(unlisted, hasLength(1));
      expect(unlisted.single.level, DoctorLevel.warning);
      expect(report.hasErrors, isFalse);
      expect(report, isNot(has(DoctorLevel.info, 'test_file_suffix')));
    });

    test('a probe that throws is a warning', () async {
      final report = await runDoctor(
        project.root,
        messagesLocale: 'en',
        patrolCli: () => throw StateError('boom'),
      );
      expect(report, has(DoctorLevel.warning, 'boom'));
    });
  });

  group('configuration', () {
    test('a missing scenario_patrol.yaml is an error', () async {
      project.delete('scenario_patrol.yaml');
      final report = await project.run();
      expect(report.hasErrors, isTrue);
      expect(report.sections.first.findings.single.level, DoctorLevel.error);
    });

    test(
      'a mistake in scenario_patrol.yaml is reported with its line',
      () async {
        project.write(
          'scenario_patrol.yaml',
          'messages:\n  locale: en\napp:\n  launch: nope\n',
        );
        final report = await project.run();
        final finding = report.sections.first.findings.firstWhere(
          (f) => f.level == DoctorLevel.error,
        );
        expect(finding.path, endsWith(':4'));
      },
    );
  });

  group('packages', () {
    test('no pub get is an error', () async {
      project.delete('.dart_tool');
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'not resolved'));
    });

    test('a broken package config is an error, not a crash', () async {
      project.write('.dart_tool/package_config.json', '{not json');
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'package_config.json'));
    });

    test('a missing scenario_patrol or patrol is an error', () async {
      project
        ..removePackage('scenario_patrol')
        ..removePackage('patrol');
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'scenario_patrol is not'));
      expect(report, has(DoctorLevel.error, 'patrol is not'));
    });

    test('a missing generator is an error', () async {
      project.removePackage('scenario_patrol_generator');
      final report = await project.run();
      expect(
        report,
        has(DoctorLevel.error, 'scenario_patrol_generator is not'),
      );
      expect(report.findings.where((f) => f.message.contains('?')), isEmpty);
    });

    test('a rootUri that is not a file is an error, not a crash', () async {
      project.write(
        '.dart_tool/package_config.json',
        jsonEncode({
          'configVersion': 2,
          'packages': [
            {'name': 'patrol', 'rootUri': 'https://example.com/patrol'},
          ],
        }),
      );
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'package_config.json'));
    });

    test('different runtime and generator versions are an error', () async {
      project.package('scenario_patrol', '0.2.0');
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'different versions'));
    });

    test('versions come from pubspec.lock when there is one', () async {
      // The package's pubspec.yaml says 4.12.0, but 4.9.0 is resolved.
      project.write(
        'pubspec.lock',
        'packages:\n'
            '  patrol:\n'
            '    dependency: "direct dev"\n'
            '    source: hosted\n'
            '    version: "4.9.0"\n',
      );
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'patrol 4.9.0 is not'));
    });

    test('a pubspec.lock that cannot be read is a warning', () async {
      project.write('pubspec.lock', 'packages: [\n');
      final report = await project.run();
      final finding = report.findings.firstWhere(
        (f) => f.message.contains('Could not read pubspec.lock'),
      );
      expect(finding.level, DoctorLevel.warning);
      expect(finding.message, contains("each package's pubspec.yaml"));
      // The versions still come from the packages.
      expect(report, has(DoctorLevel.ok, 'patrol 4.12.0'));
      expect(report.hasErrors, isFalse);

      project.write('pubspec.lock', 'packages:\n');
      expect(problems(await project.run()), isEmpty);
    });

    group('a package config above the project', () {
      /// A copy of the project's files in apps/inner, without its own
      /// package config, so the one in the project above is found.
      String inner() {
        final inner = p.join(project.root, 'apps', 'inner');
        for (final name in [
          'pubspec.yaml',
          'scenario_patrol.yaml',
          'android/app/build.gradle.kts',
          'patrol_test/launch.dart',
        ]) {
          File(p.join(inner, name))
            ..createSync(recursive: true)
            ..writeAsStringSync(
              File(p.join(project.root, name)).readAsStringSync(),
            );
        }
        return inner;
      }

      Future<DoctorReport> run(String root) => runDoctor(
        root,
        messagesLocale: 'en',
        patrolCli: () async => const PatrolCliInfo.found('4.10.0'),
      );

      test('of another project is a warning', () async {
        final report = await run(inner());
        final finding = report.findings.firstWhere(
          (f) => f.message.contains('not seem to be resolved'),
        );
        expect(finding.level, DoctorLevel.warning);
        expect(finding.path, '../../.dart_tool/package_config.json');
      });

      test('of the workspace the project is in is fine', () async {
        final root = inner();
        project.package('inner', '1.0.0');
        // The workspace lists its member at its real path.
        final config = File(
          p.join(project.root, '.dart_tool/package_config.json'),
        );
        config.writeAsStringSync(
          config.readAsStringSync().replaceFirst(
            '"../pkgs/inner"',
            '"../apps/inner"',
          ),
        );
        expect(
          await run(root),
          isNot(has(DoctorLevel.warning, 'not seem to be resolved')),
        );

        // Also when the project is reached through a symbolic link.
        if (!Platform.isWindows) {
          final link = Directory.systemTemp.createTempSync('sp_link_');
          addTearDown(() => link.deleteSync(recursive: true));
          final linked = p.join(link.path, 'inner');
          Link(linked).createSync(root);
          // The workspace is found from the real folder only, so the link
          // must lead into it: point the member at the link instead.
          config.writeAsStringSync(
            config.readAsStringSync().replaceFirst(
              '"../apps/inner"',
              jsonEncode(Uri.directory(linked).toString()),
            ),
          );
          expect(
            await run(root),
            isNot(has(DoctorLevel.warning, 'not seem to be resolved')),
          );
        }
      });
    });

    test('a generator other than the running one is a warning', () async {
      project
        ..package('scenario_patrol', '9.9.9')
        ..package('scenario_patrol_generator', '9.9.9');
      final report = await project.run();
      expect(report, has(DoctorLevel.warning, 'running'));
    });

    test('patrol outside the supported range is an error', () async {
      for (final version in ['4.9.0', '6.0.0']) {
        project.package('patrol', version);
        final report = await project.run();
        expect(report, has(DoctorLevel.error, 'patrol $version is not'));
      }
    });

    test('a missing pubspec.yaml is an error', () async {
      project.delete('pubspec.yaml');
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'no pubspec.yaml'));
    });
  });

  group('patrol_cli', () {
    test('not installed is an error', () async {
      final report = await project.run(cli: const PatrolCliInfo.notFound());
      expect(report, has(DoctorLevel.error, 'was not found'));
    });

    test('older than 4.8.0 is an error', () async {
      final report = await project.run(cli: const PatrolCliInfo.found('4.7.0'));
      expect(report, has(DoctorLevel.error, 'too old'));
    });

    test('a command that fails is an error', () async {
      final report = await project.run(
        cli: const PatrolCliInfo.failed('exit code 255'),
      );
      expect(report, has(DoctorLevel.error, 'exit code 255'));
    });

    test('a version that cannot be read is a warning', () async {
      final report = await project.run(
        cli: const PatrolCliInfo.failed('timed out', broken: false),
      );
      expect(report, has(DoctorLevel.warning, 'timed out'));
      expect(report.hasErrors, isFalse);
    });

    test('patrol 5 points to the compatibility table', () async {
      project.package('patrol', '5.0.0');
      final report = await project.run();
      expect(report, has(DoctorLevel.info, 'compatibility table'));
    });

    group('running patrol --version', () {
      late Directory bin;
      setUp(() => bin = Directory.systemTemp.createTempSync('sp_bin_'));
      tearDown(() => bin.deleteSync(recursive: true));

      String script(String name, String body, {bool executable = true}) {
        final path = p.join(bin.path, name);
        File(path).writeAsStringSync('#!/bin/sh\n$body\n');
        if (executable) Process.runSync('chmod', ['755', path]);
        return path;
      }

      final posixOnly = Platform.isWindows ? 'shell scripts' : null;

      test('a missing command is not found', () async {
        final info = await probePatrolCli(
          executable: p.join(bin.path, 'no_such_patrol'),
        );
        expect(info.notFound, isTrue);
      }, skip: posixOnly);

      test('a version is used only when the command succeeds', () async {
        final ok = await probePatrolCli(
          executable: script('ok', 'echo "patrol_cli v4.10.0"'),
        );
        expect(ok.version, '4.10.0');
        final failed = await probePatrolCli(
          executable: script('bad', 'echo "patrol_cli v4.10.0"; exit 1'),
        );
        expect(failed.version, isNull);
        expect(failed.failure, contains('exit code 1'));
        expect(failed.broken, isTrue);
        final odd = await probePatrolCli(
          executable: script('odd', 'echo "something else"'),
        );
        expect(odd.broken, isFalse);
      }, skip: posixOnly);

      test('a file that cannot be run is a failure, not missing', () async {
        final info = await probePatrolCli(
          executable: script('noexec', 'echo hi', executable: false),
        );
        expect(info.notFound, isFalse);
        expect(info.failure, isNotNull);
      }, skip: posixOnly);

      test('a child that keeps the output open does not hang', () async {
        final watch = Stopwatch()..start();
        final info = await probePatrolCli(
          executable: script('child', 'sleep 5 &\necho "patrol_cli v4.10.0"'),
          timeout: const Duration(seconds: 1),
        );
        expect(info.failure, contains('timed out'));
        expect(watch.elapsed, lessThan(const Duration(seconds: 4)));
      }, skip: posixOnly);

      test('a hanging command is killed after the timeout', () async {
        final pidFile = p.join(bin.path, 'pid');
        final watch = Stopwatch()..start();
        final info = await probePatrolCli(
          executable: script('hang', 'echo \$\$ > "$pidFile"; exec sleep 30'),
          timeout: const Duration(seconds: 1),
        );
        expect(info.failure, contains('timed out'));
        expect(info.broken, isFalse);
        expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
        final pid = File(pidFile).readAsStringSync().trim();
        // The process is gone once the kill has been delivered.
        var alive = true;
        for (var i = 0; i < 50 && alive; i++) {
          alive = Process.runSync('kill', ['-0', pid]).exitCode == 0;
          if (alive) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
        }
        expect(alive, isFalse);
      }, skip: posixOnly);
      test('a timeout kills with the process tree killer', () async {
        final killed = <int>[];
        await expectLater(
          runWithTimeout(
            script('hang2', 'exec sleep 30'),
            const [],
            const Duration(milliseconds: 500),
            kill: (process) {
              killed.add(process.pid);
              process.kill(ProcessSignal.sigkill);
            },
          ),
          throwsA(isA<TimeoutException>()),
        );
        expect(killed, hasLength(1));
      }, skip: posixOnly);

      test('the Windows tree kill still kills without taskkill', () async {
        // Here taskkill does not exist; the process itself must still go.
        final process = await Process.start('sleep', ['30']);
        await killProcessTree(process, windows: !Platform.isWindows);
        expect(
          await process.exitCode.timeout(const Duration(seconds: 10)),
          isNot(0),
        );
      }, skip: posixOnly);
    });

    test('reads the version from patrol --version output', () {
      expect(
        parsePatrolCliVersion('Some warning\npatrol_cli v4.10.0\n'),
        '4.10.0',
      );
      expect(parsePatrolCliVersion('patrol_cli 3.4.1+2'), '3.4.1+2');
      expect(parsePatrolCliVersion('command not found'), isNull);
    });
  });

  group('patrol: in pubspec.yaml', () {
    test('a missing section is an error with a snippet', () async {
      project.write('pubspec.yaml', 'name: shop\n');
      final report = await project.run();
      final finding = report.findings.firstWhere(
        (f) => f.message.contains('no patrol: section'),
      );
      expect(finding.level, DoctorLevel.error);
      expect(finding.hint, contains('package_name: com.example.shop'));
    });

    test('missing app name, package name and bundle id', () async {
      project.write('pubspec.yaml', 'name: shop\npatrol:\n  flavor: dev\n');
      final report = await project.run();
      expect(report, has(DoctorLevel.warning, 'no app_name'));
      expect(report, has(DoctorLevel.error, 'no android.package_name'));
      expect(report, has(DoctorLevel.error, 'no ios.bundle_id'));
    });

    test('a missing id is added to an existing android: / ios: map', () async {
      project.write(
        'pubspec.yaml',
        'name: shop\npatrol:\n  app_name: Shop\n'
            '  android:\n    flavor: dev\n  ios:\n    flavor: dev\n',
      );
      final report = await project.run();
      final android = report.findings.firstWhere(
        (f) => f.message.contains('no android.package_name'),
      );
      expect(
        android.hint,
        'Add this to android: under patrol::\n    package_name: com.example.shop',
      );
      final ios = report.findings.firstWhere(
        (f) => f.message.contains('no ios.bundle_id'),
      );
      expect(
        ios.hint,
        'Add this to ios: under patrol::\n    bundle_id: com.example.shop',
      );

      // Without the map, the whole map is the fix.
      project.write('pubspec.yaml', 'name: shop\npatrol:\n  app_name: Shop\n');
      final fresh = await project.run();
      expect(
        fresh.findings
            .firstWhere((f) => f.message.contains('no ios.bundle_id'))
            .hint,
        contains('  ios:\n    bundle_id:'),
      );
    });

    test('ids that differ from the native projects are warnings', () async {
      project.write(
        'pubspec.yaml',
        _pubspec
            .replaceFirst('package_name: com.example.shop', 'package_name: x.y')
            .replaceFirst('bundle_id: com.example.shop', 'bundle_id: a.b'),
      );
      final report = await project.run();
      expect(report, has(DoctorLevel.warning, 'applicationId'));
      expect(report, has(DoctorLevel.warning, 'PRODUCT_BUNDLE_IDENTIFIER'));
    });

    test('generated tests outside test_directory are an error', () async {
      project.write(
        'pubspec.yaml',
        '$_pubspec  test_directory: integration_test\n',
      );
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'outside'));
    });

    test('test_file_suffix is compared with the planned tests', () async {
      // No scenario yet: an unusual suffix is not an error.
      project.write(
        'pubspec.yaml',
        '$_pubspec  test_file_suffix: _patrol.dart\n',
      );
      var report = await project.run();
      expect(report.hasErrors, isFalse);
      expect(report, has(DoctorLevel.info, 'test_file_suffix'));

      project.write('e2e/scenarios/login.yaml', 'feature: Login\n');
      expect(await project.run(), has(DoctorLevel.error, 'login_test.dart'));

      project.write(
        'pubspec.yaml',
        '$_pubspec  test_file_suffix: login_test.dart\n',
      );
      expect(problems(await project.run()), isEmpty);

      project.write('e2e/scenarios/profile.yaml', 'feature: Profile\n');
      report = await project.run();
      expect(report, has(DoctorLevel.error, 'profile_test.dart'));

      project.write(
        'pubspec.yaml',
        '$_pubspec  test_file_suffix: _test.dart\n',
      );
      expect(problems(await project.run()), isEmpty);
    });

    test('build-time discovery cannot run under integration_test/', () async {
      project
        ..write(
          'pubspec.yaml',
          '$_pubspec  test_directory: integration_test\n'
              '  emit_test_manifest: true\n',
        )
        ..write(
          'scenario_patrol.yaml',
          'messages:\n  locale: en\npaths:\n  output: integration_test/generated\n',
        );
      expect(
        await project.run(),
        has(DoctorLevel.error, 'under integration_test/'),
      );
    });

    test('a project without android/ or ios/ skips their ids', () async {
      project
        ..delete('android')
        ..delete('ios')
        ..write('pubspec.yaml', 'name: shop\npatrol:\n  app_name: Shop\n');
      final report = await project.run();
      expect(problems(report), isEmpty);
      expect(report, has(DoctorLevel.info, 'no android/'));
      expect(report, has(DoctorLevel.info, 'no ios/'));
    });
  });

  group('platforms to check (#76)', () {
    /// An app with ios/ whose Patrol tests run on Android only: the iOS
    /// UI test target was never set up.
    void androidOnlyApp() {
      project
        ..write('ios/Runner.xcodeproj/project.pbxproj', '// no UI tests\n')
        ..delete('ios/RunnerUITests')
        ..delete('ios/Podfile')
        ..write(
          'pubspec.yaml',
          _pubspec.replaceFirst(
            '  ios:\n    bundle_id: com.example.shop\n',
            '',
          ),
        );
    }

    String scenario(String platforms, {String? filePlatforms}) =>
        'feature: Login\n'
        '${filePlatforms == null ? '' : 'platforms: $filePlatforms\n'}'
        'scenarios:\n'
        '  - name: signs in\n'
        '${platforms.isEmpty ? '' : '    platforms: $platforms\n'}'
        '    steps: []\n';

    DoctorFinding finding(DoctorReport report, String text) =>
        report.findings.firstWhere((f) => f.message.contains(text));

    test('iOS is skipped when no scenario runs on it', () async {
      androidOnlyApp();
      project
        ..write('e2e/scenarios/login.yaml', scenario('[android]'))
        ..write(
          'e2e/scenarios/cart.yaml',
          scenario('', filePlatforms: '[android, web]'),
        );
      final report = await project.run();
      expect(problems(report), isEmpty);
      expect(report.hasErrors, isFalse);
      final skipped = finding(report, 'no scenario runs on ios');
      expect(skipped.level, DoctorLevel.info);
      expect(skipped.hint, contains('doctor:\n  platforms: [android, ios]'));
      expect(report, has(DoctorLevel.ok, 'android.package_name'));
    });

    test('a complete project whose scenarios are for Android passes', () async {
      project.write('e2e/scenarios/login.yaml', scenario('[android]'));
      final report = await project.run();
      expect(problems(report), isEmpty);
      expect(report, has(DoctorLevel.info, 'no scenario runs on ios'));
      expect(report, has(DoctorLevel.ok, 'testInstrumentationRunner'));
    });

    test('Android is skipped the same way for iOS-only scenarios', () async {
      project
        ..write('android/app/build.gradle.kts', 'android {}\n')
        ..write('e2e/scenarios/login.yaml', scenario('[ios]'));
      final report = await project.run();
      expect(problems(report), isEmpty);
      expect(report, has(DoctorLevel.info, 'no scenario runs on android'));
      expect(report, has(DoctorLevel.ok, 'RunnerUITests target'));
    });

    test('scenarios without platforms keep the iOS checks', () async {
      androidOnlyApp();
      project.write('e2e/scenarios/login.yaml', scenario(''));
      final report = await project.run();
      expect(report.hasErrors, isTrue);
      expect(report, has(DoctorLevel.error, 'RunnerUITests'));
      expect(report, has(DoctorLevel.error, 'no ios.bundle_id'));
      // The iOS errors say how to stop checking iOS.
      final optOut = finding(report, 'never runs its Patrol tests on ios');
      expect(optOut.level, DoctorLevel.info);
      expect(optOut.path, 'scenario_patrol.yaml');
      expect(optOut.hint, contains('doctor:\n  platforms: [android]'));
    });

    test('no scenario yet keeps the iOS checks', () async {
      androidOnlyApp();
      expect((await project.run()).hasErrors, isTrue);
    });

    test('one scenario that can run on iOS keeps the checks', () async {
      androidOnlyApp();
      for (final (name, yaml) in [
        ('both', scenario('[android, ios]')),
        // The scenario's platforms replace the file's.
        ('override', scenario('[ios]', filePlatforms: '[android]')),
        ('unknown value', scenario('["\${platform}"]')),
        ('not a list', scenario('android')),
        ('broken file', 'feature: [\n'),
        ('no scenarios list', 'feature: Login\nplatforms: [android]\n'),
      ]) {
        project
          ..delete('e2e/scenarios')
          ..write('e2e/scenarios/login.yaml', scenario('[android]'))
          ..write('e2e/scenarios/other.yaml', yaml);
        final report = await project.run();
        expect(report.hasErrors, isTrue, reason: name);
        expect(
          report,
          isNot(has(DoctorLevel.info, 'no scenario runs on ios')),
          reason: name,
        );
      }
    });

    test(
      'doctor.platforms: [android] skips iOS whatever the scenarios',
      () async {
        androidOnlyApp();
        project
          ..write(
            'scenario_patrol.yaml',
            'messages:\n  locale: en\ndoctor:\n  platforms: [android]\n',
          )
          ..write('e2e/scenarios/login.yaml', scenario(''));
        final report = await project.run();
        expect(problems(report), isEmpty);
        final skipped = finding(report, 'does not list ios');
        expect(skipped.level, DoctorLevel.info);
        expect(skipped.path, 'scenario_patrol.yaml');
        expect(report, isNot(has(DoctorLevel.info, 'never runs')));
      },
    );

    test('doctor.platforms that lists ios checks it', () async {
      androidOnlyApp();
      project
        ..write(
          'scenario_patrol.yaml',
          'messages:\n  locale: en\ndoctor:\n  platforms: [android, ios]\n',
        )
        ..write('e2e/scenarios/login.yaml', scenario('[android]'));
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'RunnerUITests'));
      // Asked for explicitly, so no hint to opt out.
      expect(report, isNot(has(DoctorLevel.info, 'never runs')));
    });

    test('a complete project passes with both platforms listed', () async {
      project.write(
        'scenario_patrol.yaml',
        'messages:\n  locale: en\ndoctor:\n  platforms: [ios, android]\n',
      );
      final report = await project.run();
      expect(problems(report), isEmpty);
      expect(report, has(DoctorLevel.ok, 'RunnerUITests target'));
      expect(report, has(DoctorLevel.ok, 'testInstrumentationRunner'));
    });

    test('a listed platform without its folder is a warning', () async {
      project
        ..delete('ios')
        ..write(
          'scenario_patrol.yaml',
          'messages:\n  locale: en\ndoctor:\n  platforms: [android, ios]\n',
        );
      final report = await project.run();
      expect(report.hasErrors, isFalse);
      expect(report, has(DoctorLevel.warning, 'no ios/ directory'));
    });

    test('doctor.platforms is validated', () {
      Diagnostics load(String yaml) {
        project.write('scenario_patrol.yaml', yaml);
        final diags = Diagnostics();
        ScenarioPatrolConfig.load(project.root, diags, messagesLocale: 'en');
        return diags;
      }

      final ok = Diagnostics();
      project.write('scenario_patrol.yaml', 'doctor:\n  platforms: [ios]\n');
      final config = ScenarioPatrolConfig.load(project.root, ok);
      expect(ok.all, isEmpty);
      expect(config.doctorPlatforms, {model.Platform.ios});
      expect(
        ScenarioPatrolConfig.load(
          project.root,
          Diagnostics(),
          messagesLocale: 'en',
        ).doctorPlatforms,
        {model.Platform.ios},
      );

      expect(
        load('doctor:\n  platforms: [web]\n').all.single.message,
        contains('android / ios'),
      );
      expect(
        load('doctor:\n  platforms: android\n').all.single.message,
        contains('doctor.platforms'),
      );
      expect(
        load('doctor:\n  platform: [android]\n').all.single.message,
        contains('"platform"'),
      );
      expect(load('doctor: []\n').hasErrors, isTrue);
    });

    test('Japanese messages', () async {
      androidOnlyApp();
      project.write(
        'scenario_patrol.yaml',
        'messages:\n  locale: ja\ndoctor:\n  platforms: [android]\n',
      );
      final report = await project.run(locale: 'ja');
      expect(report, has(DoctorLevel.info, 'doctor.platforms に ios がない'));
    });
  });

  group('Android', () {
    test('a missing Gradle file is an error', () async {
      project.delete('android/app/build.gradle.kts');
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'build.gradle'));
    });

    test('a missing or commented-out runner is an error', () async {
      project.write(
        'android/app/build.gradle.kts',
        _gradle.replaceFirst(
          'testInstrumentationRunner =',
          '// testInstrumentationRunner =',
        ),
      );
      final report = await project.run();
      expect(
        report,
        has(DoctorLevel.error, 'testInstrumentationRunner is not'),
      );
    });

    test('a setting inside a string does not count', () async {
      project
        ..delete('android/app/build.gradle.kts')
        ..write('android/app/build.gradle', r"""
android {
    defaultConfig {
        applicationId "com.example.shop"
    }
}
def note = 'testInstrumentationRunner "pl.leancode.patrol.PatrolJUnitRunner"'
def more = '''
  execution "ANDROIDX_TEST_ORCHESTRATOR"
'''
""");
      final report = await project.run();
      expect(
        report,
        has(DoctorLevel.error, 'testInstrumentationRunner is not'),
      );
      expect(report, has(DoctorLevel.warning, 'Orchestrator is not'));
      // The real setting after a string is still read.
      project
        ..delete('android/app/build.gradle')
        ..write(
          'android/app/build.gradle.kts',
          'val note = "testInstrumentationRunner = \\"x\\""\n$_gradle',
        );
      expect(problems(await project.run()), isEmpty);
    });

    group('flavors', () {
      String gradle({
        String defaultRunner = 'pl.leancode.patrol.PatrolJUnitRunner',
        String devRunner = '',
        String prodRunner = '',
      }) {
        String runner(String r) =>
            r.isEmpty ? '' : '            testInstrumentationRunner = "$r"\n';
        return _gradle
            .replaceFirst('pl.leancode.patrol.PatrolJUnitRunner', defaultRunner)
            .replaceFirst(
              '    testOptions {',
              '    productFlavors {\n'
                  '        create("dev") {\n'
                  '            dimension = "env"\n'
                  '${runner(devRunner)}'
                  '        }\n'
                  '        create("prod") {\n'
                  '${runner(prodRunner)}'
                  '        }\n'
                  '    }\n'
                  '    testOptions {',
            );
      }

      test('the runner of the selected flavor is checked', () async {
        project
          ..write('pubspec.yaml', '$_pubspec  flavor: dev\n')
          ..write(
            'android/app/build.gradle.kts',
            gradle(devRunner: 'androidx.test.runner.AndroidJUnitRunner'),
          );
        var report = await project.run();
        // defaultConfig has the Patrol runner, which a --flavor option may
        // still give: a warning.
        expect(report.hasErrors, isFalse);
        expect(report, has(DoctorLevel.warning, 'flavor dev'));

        // With the Patrol runner nowhere, the selected flavor is an error.
        project.write(
          'android/app/build.gradle.kts',
          gradle(
            defaultRunner: 'androidx.test.runner.AndroidJUnitRunner',
            devRunner: 'androidx.test.runner.AndroidJUnitRunner',
          ),
        );
        expect(await project.run(), has(DoctorLevel.error, 'flavor dev'));
        project.write(
          'android/app/build.gradle.kts',
          gradle(devRunner: 'androidx.test.runner.AndroidJUnitRunner'),
        );

        // patrol.android.flavor wins over patrol.flavor.
        final withProd = _pubspec.replaceFirst(
          'package_name: com.example.shop\n',
          'package_name: com.example.shop\n    flavor: prod\n',
        );
        project.write('pubspec.yaml', '$withProd  flavor: dev\n');
        report = await project.run();
        expect(problems(report), isEmpty);
      });

      test('a flavor that sets the Patrol runner passes', () async {
        project
          ..write('pubspec.yaml', '$_pubspec  flavor: dev\n')
          ..write(
            'android/app/build.gradle.kts',
            gradle(
              defaultRunner: 'androidx.test.runner.AndroidJUnitRunner',
              devRunner: 'pl.leancode.patrol.PatrolJUnitRunner',
            ),
          );
        final report = await project.run();
        expect(problems(report), isEmpty);
        expect(report, has(DoctorLevel.ok, 'flavor dev'));
      });

      test('a Groovy flavor block is read', () async {
        project
          ..delete('android/app/build.gradle.kts')
          ..write('pubspec.yaml', '$_pubspec  flavor: dev\n')
          ..write('android/app/build.gradle', '''
android {
    defaultConfig {
        applicationId "com.example.shop"
        testInstrumentationRunner "pl.leancode.patrol.PatrolJUnitRunner"
        testInstrumentationRunnerArguments clearPackageData: "true"
    }
    productFlavors {
        prod { }
        dev {
            testInstrumentationRunner "androidx.test.runner.AndroidJUnitRunner"
        }
    }
    testOptions {
        execution "ANDROIDX_TEST_ORCHESTRATOR"
    }
}
dependencies {
    androidTestUtil "androidx.test:orchestrator:1.5.1"
}
''');
        expect(await project.run(), has(DoctorLevel.warning, 'flavor dev'));
      });

      test('a runner only in a flavor nobody selects is a warning', () async {
        project.write(
          'android/app/build.gradle.kts',
          gradle(
            defaultRunner: 'androidx.test.runner.AndroidJUnitRunner',
            devRunner: 'pl.leancode.patrol.PatrolJUnitRunner',
          ),
        );
        final report = await project.run();
        expect(report.hasErrors, isFalse);
        expect(report, has(DoctorLevel.warning, 'only somewhere else'));
      });

      test(
        'a runner only in a flavor, with none in defaultConfig, is a warning',
        () async {
          final text = gradle(devRunner: 'pl.leancode.patrol.PatrolJUnitRunner')
              .replaceFirst(
                '        testInstrumentationRunner = "pl.leancode.patrol.PatrolJUnitRunner"\n',
                '',
              );
          expect(text, contains('create("dev")'));
          project.write('android/app/build.gradle.kts', text);
          final report = await project.run();
          expect(report.hasErrors, isFalse);
          expect(report, has(DoctorLevel.warning, 'only somewhere else'));
        },
      );

      test('a runner set outside defaultConfig and flavors counts', () async {
        project.write(
          'android/app/build.gradle.kts',
          '${_gradle.replaceFirst('        testInstrumentationRunner = "pl.leancode.patrol.PatrolJUnitRunner"\n', '')}'
              'android.defaultConfig.testInstrumentationRunner = '
              '"pl.leancode.patrol.PatrolJUnitRunner"\n',
        );
        expect(problems(await project.run()), isEmpty);
      });

      test('the fix for a wrong flavor runner names the flavor', () async {
        project
          ..write('pubspec.yaml', '$_pubspec  flavor: dev\n')
          ..write(
            'android/app/build.gradle.kts',
            gradle(devRunner: 'androidx.test.runner.AndroidJUnitRunner'),
          );
        final report = await project.run();
        final finding = report.findings.firstWhere(
          (f) => f.message.contains('flavor dev'),
        );
        expect(finding.hint, contains('productFlavors'));
        expect(finding.hint, contains('flavor dev'));
      });

      test('flavors that keep the default runner pass', () async {
        project
          ..write('pubspec.yaml', '$_pubspec  flavor: prod\n')
          ..write('android/app/build.gradle.kts', gradle());
        expect(problems(await project.run()), isEmpty);
      });
    });

    test('another runner is an error', () async {
      project.write(
        'android/app/build.gradle.kts',
        _gradle.replaceFirst(
          'pl.leancode.patrol.PatrolJUnitRunner',
          'androidx.test.runner.AndroidJUnitRunner',
        ),
      );
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'AndroidJUnitRunner'));
    });

    test('missing clearPackageData and orchestrator are warnings', () async {
      project.write(
        'android/app/build.gradle.kts',
        _gradle
            .replaceFirst(RegExp(r'.*clearPackageData.*\n'), '')
            .replaceFirst(RegExp(r'.*ANDROIDX_TEST_ORCHESTRATOR.*\n'), ''),
      );
      final report = await project.run();
      expect(report, has(DoctorLevel.warning, 'clearPackageData'));
      expect(report, has(DoctorLevel.warning, 'Orchestrator'));
      expect(report.hasErrors, isFalse);
    });

    test('the orchestrator without its dependency is a warning', () async {
      project.write(
        'android/app/build.gradle.kts',
        _gradle.replaceFirst(RegExp(r'.*androidTestUtil.*\n'), ''),
      );
      final report = await project.run();
      expect(report, has(DoctorLevel.warning, 'androidx.test:orchestrator'));
    });

    test('hints for a Groovy build.gradle use its syntax', () async {
      project
        ..delete('android/app/build.gradle.kts')
        ..write('android/app/build.gradle', '''
android {
    defaultConfig {
        applicationId "com.example.shop"
        testInstrumentationRunner "pl.leancode.patrol.PatrolJUnitRunner"
    }
}
''');
      final report = await project.run();
      final finding = report.findings.firstWhere(
        (f) => f.message.contains('clearPackageData'),
      );
      expect(finding.path, 'android/app/build.gradle');
      expect(finding.hint, contains('android/app/build.gradle:'));
      expect(finding.hint, contains('clearPackageData: "true"'));
    });

    test('a Groovy runner in parentheses is read', () async {
      project
        ..delete('android/app/build.gradle.kts')
        ..write('android/app/build.gradle', '''
android {
    defaultConfig {
        applicationId("com.example.shop")
        testInstrumentationRunner("pl.leancode.patrol.PatrolJUnitRunner")
        testInstrumentationRunnerArguments clearPackageData: "true"
    }
    testOptions {
        execution "ANDROIDX_TEST_ORCHESTRATOR"
    }
}
dependencies {
    androidTestUtil "androidx.test:orchestrator:1.5.1"
}
''');
      expect(problems(await project.run()), isEmpty);
    });

    test('the Groovy build.gradle is read too', () async {
      project
        ..delete('android/app/build.gradle.kts')
        ..write('android/app/build.gradle', '''
android {
    defaultConfig {
        applicationId "com.example.shop"
        testInstrumentationRunner "pl.leancode.patrol.PatrolJUnitRunner"
        testInstrumentationRunnerArguments clearPackageData: "true"
    }
    testOptions {
        execution "ANDROIDX_TEST_ORCHESTRATOR"
    }
}
dependencies {
    androidTestUtil "androidx.test:orchestrator:1.5.1"
}
''');
      final report = await project.run();
      expect(problems(report), isEmpty);
    });

    test('a missing MainActivityTest is an error at the expected path', () async {
      project.delete('android/app/src/androidTest');
      final report = await project.run();
      final finding = report.findings.firstWhere(
        (f) => f.message.contains('MainActivityTest'),
      );
      expect(finding.level, DoctorLevel.error);
      expect(
        finding.path,
        'android/app/src/androidTest/java/com/example/shop/MainActivityTest.java',
      );
    });

    test('a MainActivityTest that only imports Patrol is an error', () async {
      project.write(
        'android/app/src/androidTest/java/com/example/shop/MainActivityTest.java',
        'import pl.leancode.patrol.PatrolJUnitRunner;\n'
            'public class MainActivityTest {\n'
            '  // instrumentation.runDartTest(name); listDartTests();\n'
            '}\n',
      );
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'does not hand the Dart tests'));
    });

    test(
      'a setting commented out at the end of a line is not counted',
      () async {
        project.write(
          'android/app/build.gradle.kts',
          _gradle.replaceFirst(
            '        testInstrumentationRunner =',
            '        maven { url = uri("https://example.com/repo") } '
                '// testInstrumentationRunner =',
          ),
        );
        final report = await project.run();
        expect(
          report,
          has(DoctorLevel.error, 'testInstrumentationRunner is not set'),
        );
      },
    );

    test('a backslash in a Kotlin raw string is not an escape', () async {
      project.write(
        'android/app/build.gradle.kts',
        'val note = """C:\\"""\n$_gradle',
      );
      expect(problems(await project.run()), isEmpty);
    });

    test('// inside a multi-line string is not a comment', () async {
      project.write(
        'android/app/build.gradle.kts',
        'val note = """\ntext // example"""\n$_gradle',
      );
      expect(problems(await project.run()), isEmpty);
      project
        ..delete('android/app/build.gradle.kts')
        ..write(
          'android/app/build.gradle',
          "def note = '''\ntext // example'''\n${_gradle.replaceAll(' = ', ' ')}",
        );
      expect(
        await project.run(),
        has(DoctorLevel.ok, 'testInstrumentationRunner is PatrolJUnitRunner'),
      );
    });

    test('// inside a string is not a comment', () async {
      project.write(
        'android/app/build.gradle.kts',
        _gradle.replaceFirst(
          '        testInstrumentationRunner =',
          '        val repo = "https://example.com" '
              '; testInstrumentationRunner =',
        ),
      );
      expect(problems(await project.run()), isEmpty);
    });
  });

  group('iOS', () {
    test('build-time test discovery needs the static runner', () async {
      project.write('pubspec.yaml', '$_pubspec  emit_test_manifest: true\n');
      expect(await project.run(), has(DoctorLevel.error, 'STATIC_BASE'));
      final base = _runnerUiTests.replaceFirst(
        'PATROL_INTEGRATION_TEST_IOS_RUNNER(',
        'PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(',
      );
      // The macro alone declares no tests.
      project.write('ios/RunnerUITests/RunnerUITests.m', base);
      expect(await project.run(), has(DoctorLevel.error, '#include'));
      project.write(
        'ios/RunnerUITests/RunnerUITests.m',
        '$base#include "PatrolGeneratedTests.inc"\n',
      );
      expect(problems(await project.run()), isEmpty);
    });

    test('the #include before STATIC_BASE is a warning', () async {
      project.write('pubspec.yaml', '$_pubspec  emit_test_manifest: true\n');
      final base = _runnerUiTests.replaceFirst(
        'PATROL_INTEGRATION_TEST_IOS_RUNNER(',
        'PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(',
      );
      project.write(
        'ios/RunnerUITests/RunnerUITests.m',
        base.replaceFirst(
          '@import ObjectiveC.runtime;\n',
          '@import ObjectiveC.runtime;\n#include "PatrolGeneratedTests.inc"\n',
        ),
      );
      final report = await project.run();
      expect(report.hasErrors, isFalse);
      expect(report, has(DoctorLevel.warning, 'before PATROL_INTEGRATION'));
    });

    test('a missing runner file gets the whole static file as a fix', () async {
      project
        ..write('pubspec.yaml', '$_pubspec  emit_test_manifest: true\n')
        ..delete('ios/RunnerUITests/RunnerUITests.m');
      final report = await project.run();
      final finding = report.findings.firstWhere(
        (f) => f.message.contains('RunnerUITests.m'),
      );
      expect(finding.hint, contains('@import patrol;'));
      expect(finding.hint, contains('#include "PatrolGeneratedTests.inc"'));
    });

    test('the static runner without emit_test_manifest is a warning', () async {
      // Right when every run passes --emit-test-manifest.
      final base = _runnerUiTests.replaceFirst(
        'PATROL_INTEGRATION_TEST_IOS_RUNNER(',
        'PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(',
      );
      project.write(
        'ios/RunnerUITests/RunnerUITests.m',
        '$base#include "PatrolGeneratedTests.inc"\n',
      );
      final report = await project.run();
      expect(report, has(DoctorLevel.warning, 'emit_test_manifest'));
      expect(report.hasErrors, isFalse);
    });

    test('STATIC_BASE without the #include is an error either way', () async {
      project.write(
        'ios/RunnerUITests/RunnerUITests.m',
        _runnerUiTests.replaceFirst(
          'PATROL_INTEGRATION_TEST_IOS_RUNNER(',
          'PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(',
        ),
      );
      final report = await project.run();
      final finding = report.findings.firstWhere(
        (f) => f.message.contains('without #include'),
      );
      expect(finding.level, DoctorLevel.error);
      expect(finding.hint, contains('#include "PatrolGeneratedTests.inc"'));
    });

    test('a commented-out iOS runner is an error', () async {
      project.write(
        'ios/RunnerUITests/RunnerUITests.m',
        _runnerUiTests.replaceFirst(
          'PATROL_INTEGRATION_TEST_IOS_RUNNER(',
          '// PATROL_INTEGRATION_TEST_IOS_RUNNER(',
        ),
      );
      final report = await project.run();
      expect(
        report,
        has(DoctorLevel.error, 'PATROL_INTEGRATION_TEST_IOS_RUNNER'),
      );
    });

    test('a missing RunnerUITests target is an error', () async {
      project.write(
        'ios/Runner.xcodeproj/project.pbxproj',
        _pbxproj.replaceAll('/* RunnerUITests */', '/* Other */'),
      );
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'no RunnerUITests target'));
    });

    test('a missing Xcode project is an error', () async {
      project.delete('ios/Runner.xcodeproj');
      final report = await project.run();
      expect(report, has(DoctorLevel.error, 'project.pbxproj'));
    });

    test('a RunnerUITests.m without the Patrol runner is an error', () async {
      project.delete('ios/RunnerUITests/RunnerUITests.m');
      final report = await project.run();
      expect(
        report,
        has(DoctorLevel.error, 'PATROL_INTEGRATION_TEST_IOS_RUNNER'),
      );
    });

    test('a Podfile without RunnerUITests is a warning', () async {
      project.write('ios/Podfile', "target 'Runner' do\nend\n");
      final report = await project.run();
      expect(report, has(DoctorLevel.warning, 'Podfile'));
    });

    test('no Podfile (Swift Package Manager) is fine', () async {
      project.delete('ios/Podfile');
      expect(problems(await project.run()), isEmpty);
    });
  });

  group('launch function', () {
    test('a missing launch function is an error', () async {
      project.delete('patrol_test/launch.dart');
      final report = await project.run();
      expect(report.hasErrors, isTrue);
      expect(
        report.sections
            .firstWhere((s) => s.title.startsWith('Launch'))
            .findings
            .single
            .level,
        DoctorLevel.error,
      );
    });

    test('presets without ctx.wrap are a warning', () async {
      project
        ..write('patrol_test/steps/presets.dart', _preset)
        ..write(
          'patrol_test/launch.dart',
          _launch.replaceFirst('ctx.wrap(const MyApp())', 'const MyApp()'),
        );
      final report = await project.run();
      expect(report, has(DoctorLevel.warning, 'ctx.wrap'));
    });

    test('presets with ctx.wrap pass', () async {
      project.write('patrol_test/steps/presets.dart', _preset);
      expect(problems(await project.run()), isEmpty);
    });

    test('no presets need no ctx.wrap', () async {
      project.write(
        'patrol_test/launch.dart',
        _launch.replaceFirst('ctx.wrap(const MyApp())', 'const MyApp()'),
      );
      expect(problems(await project.run()), isEmpty);
    });

    test('app.launch: widget uses no launch function', () async {
      project
        ..delete('patrol_test/launch.dart')
        ..write(
          'scenario_patrol.yaml',
          'messages:\n  locale: en\napp:\n  launch: widget\n'
              '  import: package:shop/main.dart\n  widget: const MyApp()\n',
        );
      final report = await project.run();
      expect(problems(report), isEmpty);
      expect(report, has(DoctorLevel.info, 'app.launch is widget'));
    });
  });

  group('editor', () {
    test('missing VS Code settings are a warning, the schema info', () async {
      project
        ..delete('.vscode')
        ..delete('.scenario_patrol');
      final report = await project.run();
      expect(report.hasErrors, isFalse);
      expect(report, has(DoctorLevel.warning, 'no VS Code settings'));
      expect(report, has(DoctorLevel.info, 'schema.json'));
    });

    test(
      'settings are read as JSON with comments and trailing commas',
      () async {
        project.write('.vscode/settings.json', '''
{
  // "yaml.schemas": { ".scenario_patrol/schema.json": ["**/*.yaml"] },
  "editor.tabSize": 2,
}
''');
        expect(await project.run(), has(DoctorLevel.warning, 'does not map'));

        project.write('.vscode/settings.json', '''
{
  "yaml.schemas": {
    "./.scenario_patrol/schema.json": ["e2e/scenarios/**/*.yaml",],
  },
}
''');
        expect(problems(await project.run()), isEmpty);
      },
    );

    test('flows must be mapped too when they exist', () async {
      project.write('e2e/flows/sign_in.yaml', 'flow: sign_in\nsteps: []\n');
      expect(await project.run(), has(DoctorLevel.warning, 'e2e/flows'));
    });

    test('settings that are not JSON are a warning', () async {
      project.write('.vscode/settings.json', '{ "yaml.schemas": ');
      expect(await project.run(), has(DoctorLevel.warning, 'not valid JSON'));
    });

    test('settings without the schema are a warning', () async {
      project.write('.vscode/settings.json', '{"editor.tabSize": 2}\n');
      final report = await project.run();
      final finding = report.findings.firstWhere(
        (f) => f.level == DoctorLevel.warning,
      );
      expect(finding.message, contains('does not map'));
      expect(finding.hint, contains('e2e/scenarios/**/*.yaml'));
    });
  });

  group('.gitignore', () {
    test('generated tests not ignored is a warning', () async {
      project.write('.gitignore', '/.scenario_patrol/\n');
      final report = await project.run();
      final finding = report.findings.firstWhere(
        (f) => f.level == DoctorLevel.warning,
      );
      expect(finding.message, contains('patrol_test/generated'));
      expect(finding.hint, contains('/patrol_test/generated/'));
    });

    test('committed files that are ignored are a warning', () async {
      project
        ..write(
          'scenario_patrol.yaml',
          'messages:\n  locale: en\ncommit:\n  tests: true\n',
        )
        ..write(
          '.gitignore',
          'patrol_test/\nlib/test_ids.g.dart\n.scenario_patrol\n',
        );
      final report = await project.run();
      expect(report, has(DoctorLevel.warning, 'says to commit patrol_test'));
      expect(report, has(DoctorLevel.warning, 'says to commit lib/test'));
    });

    test('every planned test file is asked about', () async {
      project
        ..write('e2e/scenarios/login.yaml', 'feature: Login\n')
        ..write('e2e/scenarios/account/profile.yaml', 'feature: Profile\n')
        ..write(
          '.gitignore',
          '/patrol_test/generated/login_test.dart\n/.scenario_patrol/\n',
        );
      final report = await project.run();
      expect(
        report,
        has(DoctorLevel.warning, 'patrol_test/generated/account/profile_test'),
      );
    });

    test('a missing .gitignore is reported, not a crash', () async {
      project.delete('.gitignore');
      final report = await project.run();
      expect(report, has(DoctorLevel.warning, 'patrol_test/generated'));
      expect(report, has(DoctorLevel.info, '.scenario_patrol'));
    });

    test('git check-ignore is used inside a repository', () async {
      final git = await Process.run('git', [
        'init',
        '-q',
        project.root,
      ]).catchError((_) => ProcessResult(0, 1, '', ''));
      if (git.exitCode != 0) {
        markTestSkipped('git is not available');
        return;
      }
      // Ignored by a pattern the simple reader does not understand.
      project.write('.gitignore', 'patrol_test/gen*/\n/.scenario_patrol/\n');
      expect(problems(await project.run()), isEmpty);

      // `*.dart` ignores the generated tests but not their directory.
      project
        ..write('e2e/scenarios/login.yaml', 'feature: Login\n')
        ..write(
          'scenario_patrol.yaml',
          'messages:\n  locale: en\ncommit:\n  tests: true\n',
        )
        ..write('.gitignore', '*.dart\n!lib/**\n/.scenario_patrol/\n');
      final report = await project.run();
      expect(report, has(DoctorLevel.warning, 'says to commit patrol_test'));
    });
  });

  group('executables (--verbose)', () {
    late Directory bin;
    setUp(() => bin = Directory.systemTemp.createTempSync('sp_path_'));
    tearDown(() => bin.deleteSync(recursive: true));

    /// An empty file that may be run.
    void executable(String path) {
      File(path).writeAsStringSync('');
      if (!Platform.isWindows) Process.runSync('chmod', ['755', path]);
    }

    final windows = Platform.isWindows;

    test('findExecutable searches PATH in order', () {
      final first = Directory(p.join(bin.path, 'a'))..createSync();
      final second = Directory(p.join(bin.path, 'b'))..createSync();
      executable(p.join(second.path, 'patrol'));
      final path = [first.path, second.path].join(windows ? ';' : ':');
      expect(
        findExecutable('patrol', environment: {'PATH': path}, windows: windows),
        p.join(second.path, 'patrol'),
      );
      // A file that cannot be run is skipped, as the shell does.
      if (!windows) {
        File(p.join(first.path, 'patrol')).writeAsStringSync('');
        expect(
          findExecutable('patrol', environment: {'PATH': path}, windows: false),
          p.join(second.path, 'patrol'),
        );
      }
      executable(p.join(first.path, 'patrol'));
      expect(
        findExecutable('patrol', environment: {'PATH': path}, windows: windows),
        p.join(first.path, 'patrol'),
      );
      // A directory of that name is not the command.
      expect(
        findExecutable('a', environment: {'PATH': bin.path}, windows: windows),
        isNull,
      );
      expect(
        findExecutable('git', environment: {'PATH': path}, windows: windows),
        isNull,
      );
    });

    test('findExecutable uses PATHEXT on Windows', () {
      File(p.join(bin.path, 'patrol.bat')).writeAsStringSync('');
      expect(
        findExecutable(
          'patrol',
          environment: {'Path': bin.path, 'PATHEXT': '.EXE;.BAT'},
          windows: true,
        ),
        p.join(bin.path, 'patrol.bat'),
      );
    });

    test('only --verbose names the executables', () async {
      executable(p.join(bin.path, 'patrol'));
      final env = {'PATH': bin.path};
      Future<DoctorReport> run({required bool verbose}) => runDoctor(
        project.root,
        messagesLocale: 'en',
        patrolCli: () async => const PatrolCliInfo.found('4.10.0'),
        verbose: verbose,
        environment: env,
      );
      final quiet = await run(verbose: false);
      expect(quiet, isNot(has(DoctorLevel.info, 'patrol: first on PATH')));
      final loud = await run(verbose: true);
      expect(
        loud,
        has(
          DoctorLevel.info,
          'patrol: first on PATH is ${p.join(bin.path, 'patrol')}',
        ),
      );
      // git is not on this PATH; the run itself used the real one (or none).
      expect(
        loud.findings.any(
          (f) =>
              f.level == DoctorLevel.info &&
              (f.message.contains('git was not found on PATH') ||
                  f.message.contains('git could not be used')),
        ),
        isTrue,
      );
      // Still a passing project.
      expect(problems(loud), isEmpty);
    });

    test('doctor takes --verbose', () async {
      final buffer = _Buffer();
      final sink = IOSink(buffer);
      final runner = CommandRunner<int>('scenario_patrol', '')
        ..addCommand(
          DoctorCommand(
            project.root,
            sink,
            messagesLocale: 'en',
            patrolCli: () async => const PatrolCliInfo.found('4.10.0'),
          ),
        );
      expect(await runner.run(['doctor', '--verbose']), 0);
      await sink.flush();
      expect(buffer.text, contains('i info: patrol'));
    });
  });

  group('output', () {
    Future<(int, String)> runCommand(_Project project, String locale) async {
      final buffer = _Buffer();
      final sink = IOSink(buffer);
      final runner = CommandRunner<int>('scenario_patrol', '')
        ..addCommand(
          DoctorCommand(
            project.root,
            sink,
            messagesLocale: locale,
            patrolCli: () async => const PatrolCliInfo.notFound(),
          ),
        );
      final code = await runner.run(['doctor']) ?? 0;
      await sink.flush();
      return (code, buffer.text);
    }

    test('exits 1 on errors and prints file and fix', () async {
      final (code, text) = await runCommand(project, 'en');
      expect(code, 1);
      expect(text, contains('✗ error: The patrol command'));
      expect(text, contains('fix: Run flutter pub global activate'));
      expect(text, contains('✓ patrol 4.12.0'));
      expect(text, contains('1 error(s), 0 warning(s)'));
    });

    test('exits 0 with warnings only', () async {
      project.write('.gitignore', '');
      final buffer = _Buffer();
      final sink = IOSink(buffer);
      final runner = CommandRunner<int>('scenario_patrol', '')
        ..addCommand(
          DoctorCommand(
            project.root,
            sink,
            messagesLocale: 'en',
            patrolCli: () async => const PatrolCliInfo.found('4.10.0'),
          ),
        );
      expect(await runner.run(['doctor']), 0);
      await sink.flush();
      expect(buffer.text, contains('! warning:'));
      expect(buffer.text, contains('file: .gitignore'));
    });

    test('--format json prints one document', () async {
      final buffer = _Buffer();
      final sink = IOSink(buffer);
      final runner = CommandRunner<int>('scenario_patrol', '')
        ..addCommand(
          DoctorCommand(
            project.root,
            sink,
            messagesLocale: 'en',
            patrolCli: () async => const PatrolCliInfo.notFound(),
          ),
        );
      project.delete('.vscode');
      expect(await runner.run(['doctor', '--format', 'json']), 1);
      await sink.flush();
      final json = jsonDecode(buffer.text) as Map<String, dynamic>;
      expect(json['command'], 'doctor');
      expect(json['ok'], isFalse);
      expect(json['summary'], {'errors': 1, 'warnings': 1, 'files': null});
      final diagnostics = (json['diagnostics'] as List)
          .cast<Map<String, dynamic>>();
      expect(diagnostics.map((d) => d['severity']), ['error', 'warning']);
      expect(diagnostics.last['file'], '.vscode/settings.json');
      final checks = [
        for (final section in (json['result'] as Map)['sections'] as List)
          ...(section as Map)['checks'] as List,
      ].cast<Map<String, dynamic>>();
      final launch = checks.firstWhere(
        (c) => '${c['message']}'.contains('launchApp'),
      );
      expect(launch['level'], 'ok');
      expect(launch['file'], isNull);
    });

    test('Japanese messages', () async {
      final (code, text) = await runCommand(project, 'ja');
      expect(code, 1);
      expect(text, contains('✗ エラー: patrol コマンド'));
      expect(text, contains('直し方:'));
    });
  });
}

class _Buffer implements StreamConsumer<List<int>> {
  final _bytes = <int>[];
  String get text => utf8.decode(_bytes);

  @override
  Future<void> addStream(Stream<List<int>> stream) =>
      stream.forEach(_bytes.addAll);

  @override
  Future<void> close() async {}
}
