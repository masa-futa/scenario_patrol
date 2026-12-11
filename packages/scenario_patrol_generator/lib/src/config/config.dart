import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../model/model.dart';
import '../model/values.dart';
import '../parser/yaml_source.dart';
import '../resolver/values.dart';
import '../schema/schema.dart' show schemaPath;
import '../validator/diagnostic.dart';
import '../validator/messages.dart';

const configFileName = 'scenario_patrol.yaml';

/// How generated tests start the app (`app.launch`).
enum LaunchMode { function, widget, main }

/// `scenario_patrol.yaml`, with defaults filled in.
class ScenarioPatrolConfig {
  ScenarioPatrolConfig({
    required this.root,
    this.scenarios = 'e2e/scenarios',
    this.flows = 'e2e/flows',
    this.ids = 'e2e/test_ids.yaml',
    this.steps = 'patrol_test/steps',
    this.output = 'patrol_test/generated',
    this.idsDart = 'lib/test_ids.g.dart',
    this.commitTests = false,
    this.commitIds = true,
    this.launch = LaunchMode.function,
    this.locale,
    this.appImport,
    this.appWidget,
    TesterConfig? testerConfig,
    this.messagesLocale = 'en',
    this.doctorPlatforms,
    this.usable = true,
  }) : testerConfig = testerConfig ?? TesterConfig();

  /// Absolute path of the project root.
  final String root;

  // Paths relative to [root], with `/` separators.
  final String scenarios;
  final String flows;
  final String ids;
  final String steps;
  final String output;
  final String idsDart;

  final bool commitTests;
  final bool commitIds;

  final LaunchMode launch;
  final String? locale;
  final String? appImport;
  final String? appWidget;

  /// Project-wide `PatrolTesterConfig` overrides (`config:`).
  final TesterConfig testerConfig;

  /// Language of validation messages (`messages.locale`).
  final String messagesLocale;

  /// The platforms whose setup `doctor` checks (`doctor.platforms`): only
  /// [Platform.android] and [Platform.ios]. Null when not set, and then
  /// `doctor` decides from the project's folders and scenarios.
  final Set<Platform>? doctorPlatforms;

  /// False when the file is missing or is not valid YAML. Other mistakes
  /// fall back to defaults, so the rest of the project is still checked.
  final bool usable;

  Messages get messages => Messages.forLocale(messagesLocale);

  /// Directories searched for `@ScenarioStep` and `@ScenarioLaunch`: the
  /// custom step directory and the directory that holds [output] (for
  /// `patrol_test/launch.dart`), excluding generated files.
  List<String> get dartSearchDirs {
    final testRoot = p.posix.dirname(output);
    final dirs = <String>[testRoot];
    if (!p.posix.isWithin(testRoot, steps) && steps != testRoot) {
      dirs.add(steps);
    }
    return dirs;
  }

  String abs(String relative) => p.join(root, p.joinAll(relative.split('/')));

  /// Loads `scenario_patrol.yaml` from [root]. Problems go to [diags]; the
  /// returned config uses defaults for anything that could not be read.
  ///
  /// [messagesLocale] overrides `messages.locale` (for tests).
  static ScenarioPatrolConfig load(
    String root,
    Diagnostics diags, {
    String? messagesLocale,
  }) {
    final file = File(p.join(root, configFileName));
    String? text;
    FileSystemException? readError;
    if (file.existsSync()) {
      try {
        text = file.readAsStringSync();
      } on FileSystemException catch (e) {
        readError = e;
      }
    }
    var msgLocale = messagesLocale ?? 'en';
    var msg = Messages.forLocale(msgLocale);
    if (text == null) {
      if (readError == null) {
        diags.error(
          msg.configMissing(configFileName),
          path: configFileName,
          hint: msg.configMissingHint,
        );
      } else {
        diags.error(
          msg.configUnreadable(
            configFileName,
            readError.osError?.message ?? readError.message,
          ),
          path: configFileName,
        );
      }
      return ScenarioPatrolConfig(
        root: root,
        usable: false,
        messagesLocale: msgLocale,
      );
    }
    // Problems in the config itself are reported in its own language too.
    final source = parseYaml(
      configFileName,
      text,
      diags,
      msg,
      messagesFor: (root) {
        msgLocale = messagesLocale ?? _localeOf(root) ?? 'en';
        return msg = Messages.forLocale(msgLocale);
      },
    );
    final node = source.root;
    if (node == null) {
      return ScenarioPatrolConfig(
        root: root,
        usable: false,
        messagesLocale: msgLocale,
      );
    }
    final read = ValueReader(diags, msg);
    final top = read.map(node, configFileName);
    if (top == null) {
      return ScenarioPatrolConfig(
        root: root,
        usable: false,
        messagesLocale: msgLocale,
      );
    }
    checkKeys(
      top,
      diags,
      msg,
      where: configFileName,
      allowed: const ['paths', 'commit', 'app', 'config', 'messages', 'doctor'],
    );

    final paths = <String, String>{};
    if (nodeFor(top, 'paths') case final n?) {
      final m = read.map(n, 'paths');
      if (m != null) {
        const keys = [
          'scenarios',
          'flows',
          'ids',
          'steps',
          'output',
          'ids_dart',
        ];
        checkKeys(m, diags, msg, where: 'paths', allowed: keys);
        for (final key in keys) {
          if (nodeFor(m, key) case final v?) {
            final s = read.string(v, 'paths.$key');
            if (s == null) continue;
            final normalized = _normalize(s);
            // Generation writes and deletes files under these paths, so they
            // must stay inside the project.
            if (p.posix.isAbsolute(normalized) ||
                RegExp(r'^[A-Za-z]:').hasMatch(normalized) ||
                normalized == '..' ||
                normalized.startsWith('../')) {
              diags.error(
                msg.pathOutsideProject('paths.$key', s),
                span: spanOf(v),
              );
              continue;
            }
            // `generate` would read the catalog from, or write the
            // constants to, the file it then replaces with the schema.
            if (normalized == schemaPath) {
              diags.error(msg.pathReserved('paths.$key', s), span: spanOf(v));
              continue;
            }
            paths[key] = normalized;
          }
        }
      }
    }

    bool? commitTests;
    bool? commitIds;
    if (nodeFor(top, 'commit') case final n?) {
      final m = read.map(n, 'commit');
      if (m != null) {
        checkKeys(
          m,
          diags,
          msg,
          where: 'commit',
          allowed: const ['tests', 'ids'],
        );
        if (nodeFor(m, 'tests') case final v?) {
          commitTests = read.boolean(v, 'commit.tests');
        }
        if (nodeFor(m, 'ids') case final v?) {
          commitIds = read.boolean(v, 'commit.ids');
        }
      }
    }

    var launch = LaunchMode.function;
    String? locale;
    String? appImport;
    String? appWidget;
    if (nodeFor(top, 'app') case final n?) {
      final m = read.map(n, 'app');
      if (m != null) {
        checkKeys(
          m,
          diags,
          msg,
          where: 'app',
          allowed: const ['launch', 'locale', 'import', 'widget'],
        );
        if (nodeFor(m, 'launch') case final v?) {
          final mode = read.choice(v, [
            for (final l in LaunchMode.values) l.name,
          ]);
          if (mode != null) launch = LaunchMode.values.byName(mode);
        }
        if (nodeFor(m, 'locale') case final v?) {
          locale = read.string(v, 'app.locale');
          if (locale != null && !_languageTag.hasMatch(locale)) {
            diags.error(
              msg.invalidAppLocale(locale),
              span: spanOf(v),
              hint: msg.invalidAppLocaleHint,
            );
            locale = null;
          } else if (locale != null) {
            locale = canonicalLanguageTag(locale);
          }
        }
        if (nodeFor(m, 'import') case final v?) {
          appImport = read.string(v, 'app.import');
        }
        if (nodeFor(m, 'widget') case final v?) {
          appWidget = read.string(v, 'app.widget');
        }
        if (launch != LaunchMode.function && appImport == null) {
          diags.error(msg.widgetLaunchNeeds('import'), span: spanOf(m));
        }
        if (launch == LaunchMode.widget && appWidget == null) {
          diags.error(msg.widgetLaunchNeeds('widget'), span: spanOf(m));
        }
      }
    }

    var testerConfig = TesterConfig();
    if (nodeFor(top, 'config') case final n?) {
      testerConfig = readTesterConfig(n, read, diags, msg) ?? testerConfig;
    }

    if (nodeFor(top, 'messages') case final n?) {
      final m = read.map(n, 'messages');
      if (m != null) {
        checkKeys(m, diags, msg, where: 'messages', allowed: const ['locale']);
        if (nodeFor(m, 'locale') case final v?) {
          read.choice(v, Messages.locales);
        }
      }
    }

    Set<Platform>? doctorPlatforms;
    if (nodeFor(top, 'doctor') case final n?) {
      final m = read.map(n, 'doctor');
      if (m != null) {
        checkKeys(m, diags, msg, where: 'doctor', allowed: const ['platforms']);
        if (nodeFor(m, 'platforms') case final v?) {
          final list = read.list(v, 'doctor.platforms');
          if (list != null) {
            doctorPlatforms = {
              for (final item in list.nodes)
                if (read.choice(item, const ['android', 'ios']) case final s?)
                  Platform.values.byName(s),
            };
          }
        }
      }
    }

    final defaults = ScenarioPatrolConfig(root: root);
    return ScenarioPatrolConfig(
      root: root,
      scenarios: paths['scenarios'] ?? defaults.scenarios,
      flows: paths['flows'] ?? defaults.flows,
      ids: paths['ids'] ?? defaults.ids,
      steps: paths['steps'] ?? defaults.steps,
      output: paths['output'] ?? defaults.output,
      idsDart: paths['ids_dart'] ?? defaults.idsDart,
      commitTests: commitTests ?? defaults.commitTests,
      commitIds: commitIds ?? defaults.commitIds,
      launch: launch,
      locale: locale,
      appImport: appImport,
      appWidget: appWidget,
      testerConfig: testerConfig,
      messagesLocale: msgLocale,
      doctorPlatforms: doctorPlatforms,
    );
  }

  /// `messages.locale` of a parsed config, if it names a known language.
  static String? _localeOf(YamlNode? root) {
    final messages = root is YamlMap ? root['messages'] : null;
    final locale = messages is Map ? messages['locale'] : null;
    return Messages.locales.contains(locale) ? locale as String : null;
  }
}

/// Reads a `config:` map (project or file) of `PatrolTesterConfig` values.
TesterConfig? readTesterConfig(
  YamlNode node,
  ValueReader read,
  Diagnostics diags,
  Messages msg,
) {
  final m = read.map(node, 'config');
  if (m == null) return null;
  checkKeys(m, diags, msg, where: 'config', allowed: TesterConfig.keys);
  final values = <String, DartValue>{};
  for (final key in TesterConfig.keys) {
    final v = nodeFor(m, key);
    if (v == null) continue;
    if (key == 'settlePolicy') {
      final policy = read.choice(v, settlePolicies);
      if (policy != null) values[key] = DartLiteral('SettlePolicy.$policy');
    } else {
      final d = read.duration(v);
      if (d != null) values[key] = d;
    }
  }
  return TesterConfig(values);
}

const settlePolicies = ['settle', 'trySettle', 'noSettle'];

/// A language tag `app.locale` can name: a language, then optionally a
/// script (four letters) and a region (two letters or three digits),
/// separated by `-` or `_`. The runtime turns it into a Flutter `Locale`.
final _languageTag = RegExp(
  r'^[a-zA-Z]{2,3}([-_][a-zA-Z]{4})?([-_]([a-zA-Z]{2}|[0-9]{3}))?$',
);

/// [tag], already matched by `_languageTag`, with `-` between its parts and
/// each part in its usual case: the language in lowercase, the script in
/// title case, the region in uppercase (`EN_us` → `en-US`, `zh-hant-tw` →
/// `zh-Hant-TW`). Flutter's `Locale` compares its codes as written, so
/// `EN` and `en` have to give the same tag.
String canonicalLanguageTag(String tag) {
  final parts = tag.split(RegExp('[-_]'));
  return [
    parts.first.toLowerCase(),
    for (final part in parts.skip(1))
      part.length == 4
          ? part[0].toUpperCase() + part.substring(1).toLowerCase()
          : part.toUpperCase(),
  ].join('-');
}

String _normalize(String path) => p.posix.normalize(path.replaceAll(r'\', '/'));
