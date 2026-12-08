import 'dart:io';

import 'package:path/path.dart' as p;

import '../config/config.dart';
import '../generator.dart';
import '../resolver/id_catalog.dart';
import '../resolver/key_usage.dart';
import '../validator/diagnostic.dart';
import '../validator/messages.dart';
import 'report.dart';

/// What `ids` was asked to do.
class IdsOptions {
  const IdsOptions({
    this.check = false,
    this.fatalUnused = false,
    this.dirs = const ['lib'],
  });

  /// Compare the catalog with the keys in [dirs].
  final bool check;

  /// Exit 1 when an identifier is unused (for CI).
  final bool fatalUnused;

  /// Directories with the app's Dart code, relative to the project root.
  final List<String> dirs;
}

/// Lists the identifier catalog, and with [IdsOptions.check] says which
/// identifiers the app never gives a widget as its key. Returns the exit
/// code.
///
/// Only problems of the configuration and the catalog are reported:
/// scenarios are read for which ones name each identifier, and their own
/// problems are `validate`'s.
int runIds(
  String root,
  Reporter report,
  IOSink out, {
  IdsOptions options = const IdsOptions(),
  String? messagesLocale,
}) {
  final configDiags = Diagnostics();
  final config = ScenarioPatrolConfig.load(
    root,
    configDiags,
    messagesLocale: messagesLocale,
  );
  final msg = config.messages;
  if (!config.usable) {
    report.diagnosticsFound(configDiags.sorted, msg);
    return 1;
  }
  final diags = Diagnostics()..addAll(configDiags);
  IdCatalog catalog;
  // Which scenarios use each identifier is not known when the scenario
  // folders could not be listed; the catalog is still listed and checked.
  var scenariosKnown = true;
  try {
    final result = runPipeline(root, messagesLocale: messagesLocale);
    catalog = result.catalog!;
    diags.all.addAll(result.diags.all.where((d) => d.file == config.ids));
  } on FileSystemException catch (e) {
    scenariosKnown = false;
    catalog = IdCatalog.load(config, diags, msg);
    final path = e.path == null
        ? config.scenarios
        : p.relative(e.path!, from: config.root).replaceAll(r'\', '/');
    diags.warning(
      msg.idsScenariosUnreadable(path, e.osError?.message ?? e.message),
      path: path,
    );
  }
  List<String>? scenariosOf(String name) =>
      scenariosKnown ? _sorted(catalog.usedBy[name]) : null;

  List<IdCheck>? checks;
  KeyScan? scan;
  if (options.check) {
    final missing = [
      for (final dir in options.dirs)
        if (!Directory(config.abs(dir)).existsSync()) dir,
    ];
    for (final dir in missing) {
      // Nothing found in a directory that is not there would make every
      // identifier look unused.
      diags.error(msg.idsDirMissing(dir), path: dir, hint: msg.idsDirHint);
    }
    if (missing.isEmpty) {
      scan = scanKeys(config.root, options.dirs, catalog);
      scan.unreadable.forEach((file, reason) {
        diags.warning(msg.idsDartUnreadable(file, reason), path: file);
      });
      checks = checkIds(catalog, scan);
      final where = options.dirs.join(', ');
      for (final c in checks) {
        if (c.usage != IdUsage.unused) continue;
        final name = c.entry.name;
        final constant = 'TestIds.${testIdConstName(name)}';
        final scenarios = scenariosOf(name) ?? const [];
        diags.warning(
          scenarios.isEmpty
              ? msg.idUnused(name, constant, where)
              : msg.idUnusedInScenarios(
                  name,
                  constant,
                  where,
                  scenarios.join(', '),
                ),
          span: c.entry.span,
          path: catalog.path,
          hint: msg.idUnusedHint(constant, catalog.path),
        );
      }
    }
  }
  report.diagnosticsFound(diags.sorted, msg);

  final byName = {for (final c in checks ?? <IdCheck>[]) c.entry.name: c};
  Map<String, Object?> site(KeySite s) => {
    'file': s.file,
    'line': s.line,
    'source': s.source,
  };
  report.result = {
    'catalog': catalog.path,
    'dirs': options.check ? options.dirs : null,
    'identifiers': [
      for (final e in catalog.entries)
        {
          'name': e.name,
          'category': e.category,
          'description': e.description,
          'constant': testIdConstName(e.name),
          'line': e.line,
          'scenarios': scenariosOf(e.name),
          'app': byName[e.name]?.usage.name,
          'keys': byName[e.name]?.sites.map(site).toList(),
        },
    ],
  };

  if (!report.json) {
    _printText(out, catalog, checks, options, msg, scenariosKnown);
  }

  if (diags.hasErrors && options.check) return 1;
  final unused = checks?.where((c) => c.usage == IdUsage.unused).length ?? 0;
  if (options.fatalUnused && unused > 0) return 1;
  return 0;
}

List<String> _sorted(Set<String>? files) => [...?files]..sort();

void _printText(
  IOSink out,
  IdCatalog catalog,
  List<IdCheck>? checks,
  IdsOptions options,
  Messages msg,
  bool scenariosKnown,
) {
  if (catalog.entries.isEmpty) {
    out.writeln(msg.idsEmpty(catalog.path));
    return;
  }
  final byName = {for (final c in checks ?? <IdCheck>[]) c.entry.name: c};
  final width = catalog.entries
      .map((e) => e.name.length)
      .reduce((a, b) => a > b ? a : b);
  String? category;
  for (final e in catalog.entries) {
    if (e.category != category) {
      if (category != null) out.writeln();
      category = e.category;
      out.writeln(category);
    }
    final mark = switch (byName[e.name]?.usage) {
      null => '',
      IdUsage.used => '✓ ',
      IdUsage.unused => '✗ ',
      IdUsage.unknown => '? ',
    };
    final noScenario = scenariosKnown && catalog.usedBy[e.name] == null
        ? '  ${msg.idsNoScenario}'
        : '';
    out.writeln(
      '  $mark${e.name.padRight(width)}  ${e.description}$noScenario'
          .trimRight(),
    );
  }
  if (checks == null) return;

  final unknown = [
    for (final c in checks)
      if (c.usage == IdUsage.unknown) c,
  ];
  if (unknown.isNotEmpty) {
    out.writeln();
    out.writeln(msg.idsUnknownHeader);
    for (final c in unknown) {
      out.writeln('  ${c.entry.name}');
      for (final s in c.sites) {
        final source = s.source;
        out.writeln(
          '    ${s.location}${source == null ? '' : '  ${_short(source)}'}',
        );
      }
    }
  }
  out.writeln();
  int count(IdUsage u) => checks.where((c) => c.usage == u).length;
  out.writeln(
    msg.idsChecked(
      checks.length,
      options.dirs.join(', '),
      used: count(IdUsage.used),
      unused: count(IdUsage.unused),
      unknown: count(IdUsage.unknown),
    ),
  );
}

/// A long key expression, cut to fit a line.
String _short(String source) =>
    source.length <= 80 ? source : '${source.substring(0, 77)}...';
