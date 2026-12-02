import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/src/resolver/patrol_api.dart';
import 'package:test/test.dart';

/// A tiny stand-in for the patrol package, shaped like patrol 4.x.
const _platformAutomator = '''
/// Mobile-specific automator.
class MobileAutomator {
  /// Opens the URL specified by [url].
  ///
  /// More details that completion does not need.
  Future<void> openUrl(String url) async {}

  Future<void> tap(CompoundSelector selector, {Duration? timeout}) async {}

  /// Needs an Offset, which YAML cannot write.
  Future<void> tapAt(Offset location, {String? appId}) async {}

  /// The optional Offset is simply not offered.
  Future<void> enterText(
    CompoundSelector selector, {
    required String text,
    Offset? tapLocation,
  }) async {}

  Future<bool> isPermissionDialogVisible() async => false;

  @Deprecated('Use something else')
  Future<void> oldThing() async {}

  @experimental
  Future<void> setFoldPosture() async {}

  Future<void> _private() async {}

  Future<void> markPatrolAppServiceReady() async {}
}
''';

const _mobileInterface = '''
abstract interface class MobileAutomator {
  Future<void> pressHome();
  Future<void> configure();
}
''';

const _androidAutomator = '''
/// Android automator.
abstract interface class AndroidAutomator implements MobileAutomator {
  Future<void> pressBack();
  Future<void> tap(AndroidSelector selector, {Duration? timeout});
  Future<void> setMockLocation(double latitude, double longitude);
}
''';

const _iosAutomator = '''
@immutable
abstract interface class IOSAutomator implements MobileAutomator {
  Future<void> closeHeadsUpNotification();
}
''';

const _contracts = '''
class AndroidSelector with Equatable {
  final String? resourceName;
  final int? instance;
  final bool? isEnabled;
  final List<String>? notSupported;
}

class IOSSelector with Equatable {
  final String? label;
  final IOSElementType? elementType;
}
''';

void main() {
  late Directory dir;
  late String lib;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('scenario_patrol_api_');
    final pkg = p.join(dir.path, 'cache', 'patrol-9.9.9');
    lib = p.join(pkg, 'lib');
    final platform = p.join(lib, 'src', 'platform');
    void write(String path, String content) {
      File(path)
        ..createSync(recursive: true)
        ..writeAsStringSync(content);
    }

    write(p.join(pkg, 'pubspec.yaml'), 'name: patrol\nversion: 9.9.9\n');
    write(p.join(platform, 'platform_automator.dart'), _platformAutomator);
    write(
      p.join(platform, 'mobile', 'mobile_automator.dart'),
      _mobileInterface,
    );
    write(
      p.join(platform, 'android', 'android_automator.dart'),
      _androidAutomator,
    );
    write(p.join(platform, 'ios', 'ios_automator.dart'), _iosAutomator);
    write(p.join(platform, 'contracts', 'contracts.dart'), _contracts);
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('reads the methods YAML can call', () {
    final api = PatrolApi.read(lib, version: '9.9.9');

    expect(api.mobile.keys, unorderedEquals(['openUrl', 'tap', 'enterText']));
    expect(
      api.mobile['openUrl']!.description,
      'Opens the URL specified by [url].',
    );
    final enterText = api.mobile['enterText']!;
    expect([for (final x in enterText.params) x.name], ['selector', 'text']);
    expect(enterText.params.first.kind, NativeParamKind.mobileSelector);
    expect(enterText.params.first.positional, isTrue);
    expect(enterText.params.last.required, isTrue);

    // The shared interface comes with each platform; plumbing does not.
    expect(
      api.android.keys,
      unorderedEquals(['pressHome', 'pressBack', 'tap', 'setMockLocation']),
    );
    expect(
      api.android['tap']!.params.first.kind,
      NativeParamKind.androidSelector,
    );
    expect(
      api.ios.keys,
      unorderedEquals(['pressHome', 'closeHeadsUpNotification']),
    );

    expect(api.androidSelectorFields, {
      'resourceName': NativeParamKind.string,
      'instance': NativeParamKind.integer,
      'isEnabled': NativeParamKind.boolean,
    });
    expect(api.iosSelectorFields, {'label': NativeParamKind.string});
  });

  test('finds patrol through package_config.json in a parent directory', () {
    final project = p.join(dir.path, 'workspace', 'app');
    Directory(project).createSync(recursive: true);
    final config = File(
      p.join(dir.path, 'workspace', '.dart_tool', 'package_config.json'),
    )..createSync(recursive: true);
    config.writeAsStringSync(
      jsonEncode({
        'configVersion': 2,
        'packages': [
          {
            'name': 'patrol',
            'rootUri': '../../cache/patrol-9.9.9',
            'packageUri': 'lib/',
          },
        ],
      }),
    );

    final api = locatePatrolApi(project);
    expect(api, isNotNull);
    expect(api!.version, '9.9.9');
    expect(api.mobile, contains('openUrl'));
  });

  test('is null when the project has not resolved patrol', () {
    final config = File(p.join(dir.path, '.dart_tool', 'package_config.json'))
      ..createSync(recursive: true);
    config.writeAsStringSync(jsonEncode({'configVersion': 2, 'packages': []}));
    expect(locatePatrolApi(dir.path), isNull);
  });
}
