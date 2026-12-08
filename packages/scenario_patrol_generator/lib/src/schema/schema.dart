import 'dart:convert';

import '../config/config.dart';
import '../model/model.dart';
import '../resolver/dart_discovery.dart';
import '../resolver/flows.dart';
import '../resolver/id_catalog.dart';
import '../resolver/patrol_api.dart';
import '../steps/registry.dart';
import '../validator/messages.dart';

/// Where `generate` and `schema` write the JSON Schema, relative to the
/// project root. It depends on the project's catalog, custom steps and
/// patrol version, so it is not committed.
const schemaPath = '.scenario_patrol/schema.json';

/// The schema's `title`, which marks a file at [schemaPath] as written by
/// scenario_patrol (JSON has no comments for the marker tests carry).
const schemaTitle = 'scenario_patrol scenario';

/// Whether [content] is a schema scenario_patrol wrote, and so may be
/// replaced.
bool isGeneratedSchema(String content) {
  try {
    final json = jsonDecode(content);
    return json is Map && json['title'] == schemaTitle;
  } on FormatException {
    return false;
  }
}

typedef Json = Map<String, Object?>;

/// Builds the JSON Schema that gives editors completion and inline errors
/// for scenario files: built-in steps, the identifier catalog, custom steps
/// and the `$.platform` methods of the resolved patrol package.
///
/// It is a guide for writing, not the validator: anything it accepts is
/// still checked by `validate`, which reports what a schema cannot (unknown
/// variables, platform rules, ...).
class SchemaBuilder {
  SchemaBuilder({
    required this.catalog,
    required this.dart,
    required this.patrol,
    required this.msg,
    FlowLibrary? flows,
  }) : flows = flows ?? FlowLibrary.empty();

  final IdCatalog catalog;
  final DartDiscovery dart;

  /// Null when the project's patrol package was not found: `platform:` is
  /// then offered without its method list.
  final PatrolApi? patrol;
  final Messages msg;

  /// The project's flows, offered for `include`.
  final FlowLibrary flows;

  static const _ref = r'$ref';

  Json ref(String name) => {_ref: '#/definitions/$name'};

  /// [schema] with a description that editors show; `$ref` siblings are
  /// ignored in draft-07, so a reference is wrapped in `allOf`.
  Json described(Json schema, String? description) {
    if (description == null) return schema;
    if (schema.containsKey(_ref)) {
      return {
        'description': description,
        'allOf': [schema],
      };
    }
    return {...schema, 'description': description};
  }

  Json get duration => ref('duration');

  /// What `validate` reads as text: any scalar but null, written as is
  /// (`text: 123456` types "123456"), so editors must not flag numbers.
  static const textTypes = ['string', 'number', 'boolean'];

  static Json _const(String value, String? description) => {
    'const': value,
    if (description != null && description.isNotEmpty)
      'description': description,
  };

  /// A step value that is either the element alone or a map with `target`
  /// and named parameters. With [required] parameters only the map works.
  Json targetWith(
    Map<String, Json> params, {
    List<String> required = const [],
    String target = 'target',
  }) {
    final map = {
      'type': 'object',
      'properties': {'target': ref(target), ...params},
      'required': ['target', ...required],
      'additionalProperties': false,
    };
    if (required.isNotEmpty) return map;
    if (params.isEmpty) return ref(target);
    return {
      'anyOf': [ref(target), map],
    };
  }

  /// Patrol's named parameters, by the names the steps accept.
  Json patrolParam(String name) => switch (name) {
    'settlePolicy' => {
      'enum': settlePolicies,
      'description': msg.schemaSettlePolicy,
    },
    'hideKeyboard' => {'type': 'boolean'},
    'maxScrolls' => {'type': 'integer', 'minimum': 0},
    'step' => {'type': 'number'},
    'scrollDirection' => {
      'enum': const ['up', 'down', 'left', 'right'],
    },
    'view' => ref('target'),
    _ => duration,
  };

  Map<String, Json> patrolParams(List<String> names) => {
    for (final n in names) n: patrolParam(n),
  };

  /// The value schema of each built-in step.
  Json stepValue(String step) => switch (step) {
    'tap' || 'longPress' => targetWith(
      patrolParams(const ['settlePolicy', 'visibleTimeout', 'settleTimeout']),
    ),
    'enterText' => targetWith(
      {
        'text': {'type': textTypes},
        ...patrolParams(const [
          'hideKeyboard',
          'settlePolicy',
          'visibleTimeout',
          'settleTimeout',
        ]),
      },
      required: const ['text'],
    ),
    'clear' => targetWith(
      patrolParams(const [
        'hideKeyboard',
        'settlePolicy',
        'visibleTimeout',
        'settleTimeout',
      ]),
    ),
    'scrollTo' => targetWith(
      patrolParams(const [
        'view',
        'scrollDirection',
        'maxScrolls',
        'step',
        'settlePolicy',
        'dragDuration',
        'settleBetweenScrollsTimeout',
      ]),
    ),
    'swipe' => targetWith(
      {
        'direction': {
          'enum': const ['up', 'down', 'left', 'right'],
        },
        'distance': {'type': 'number', 'exclusiveMinimum': 0},
      },
      required: const ['direction'],
    ),
    'pullToRefresh' => ref('target'),
    'see' ||
    'notSee' ||
    'seeEnabled' ||
    'seeDisabled' ||
    'waitUntilVisible' ||
    'waitUntilExists' ||
    'waitUntilGone' => targetWith(patrolParams(const ['timeout'])),
    'seeCount' => targetWith(
      {
        'count': {'type': 'integer', 'minimum': 0},
      },
      required: const ['count'],
    ),
    'seeText' => targetWith(
      {
        'text': {'type': textTypes},
        ...patrolParams(const ['timeout']),
      },
      required: const ['text'],
    ),
    'pump' => duration,
    'permission' => {
      'anyOf': [
        {
          'enum': const ['allow', 'allowOnce', 'deny'],
        },
        {
          'type': 'object',
          'properties': {
            'location': {
              'enum': const ['fine', 'coarse'],
            },
          },
          'required': const ['location'],
          'additionalProperties': false,
        },
      ],
    },
    'screenshot' || 'log' || 'openUrl' => {'type': textTypes},
    'nativeTap' => targetWith(
      patrolParams(const ['timeout']),
      target: 'nativeTarget',
    ),
    'nativeEnterText' => targetWith(
      {
        'text': {'type': textTypes},
        ...patrolParams(const ['timeout']),
      },
      required: const ['text'],
      target: 'nativeTarget',
    ),
    'platform' => _platform(),
    'repeat' => {
      'type': 'object',
      'properties': {
        'times': {'type': 'integer', 'minimum': 1},
        'steps': ref('nestedSteps'),
      },
      'required': const ['times', 'steps'],
      'additionalProperties': false,
    },
    'ifVisible' => {
      'type': 'object',
      'properties': {
        'target': ref('target'),
        'then': ref('nestedSteps'),
        'else': ref('nestedSteps'),
      },
      'required': const ['target', 'then'],
      'additionalProperties': false,
    },
    'onPlatform' => {
      'type': 'object',
      'properties': {
        for (final p in Platform.values) p.name: ref('nestedSteps'),
      },
      'minProperties': 1,
      'additionalProperties': false,
    },
    'optional' => ref('nestedSteps'),
    'step' => _customStep(),
    'include' => _include(),
    _ => throw ArgumentError.value(step, 'step', 'has no schema'),
  };

  Json build() {
    final bare = <Json>[];
    final valued = <String, Json>{};
    for (final step in builtInSteps.values) {
      final description = msg.stepDescription(step.name);
      if (step.takesValue) {
        valued[step.name] = described(stepValue(step.name), description);
      } else {
        bare.add(_const(step.name, description));
      }
    }

    final config = {
      'type': 'object',
      'properties': {
        for (final key in TesterConfig.keys) key: patrolParam(key),
      },
      'additionalProperties': false,
    };
    final platforms = {
      'type': 'array',
      'items': {
        'enum': [for (final p in Platform.values) p.name],
      },
      'uniqueItems': true,
    };
    final tags = {
      'type': 'array',
      'items': {'type': textTypes},
    };

    return {
      r'$schema': 'http://json-schema.org/draft-07/schema#',
      'title': schemaTitle,
      'type': 'object',
      'properties': {
        'feature': {'type': textTypes, 'description': msg.schemaFeature},
        'tags': described(tags, msg.schemaTags),
        'platforms': described(platforms, msg.schemaPlatforms),
        'vars': {
          'type': 'object',
          'additionalProperties': {
            'type': ['string', 'number'],
          },
          'description': msg.schemaVars,
        },
        'config': described(config, msg.schemaConfig),
        'given': described(ref('given'), msg.schemaGiven),
        'app': described(ref('app'), msg.schemaApp),
        'background': described(ref('steps'), msg.schemaBackground),
        'teardown': described(ref('steps'), msg.schemaTeardown),
        'scenarios': {
          'type': 'array',
          'items': ref('scenario'),
          'description': msg.schemaScenarios,
        },
        // A flow file (under paths.flows) has these keys instead.
        'flow': {'type': 'string', 'description': msg.schemaFlowName},
        'description': {
          'type': 'string',
          'description': msg.schemaFlowDescription,
        },
        'params': {
          'type': 'array',
          'items': {'type': 'string'},
          'uniqueItems': true,
          'description': msg.schemaFlowParams,
        },
        'steps': described(ref('steps'), msg.schemaFlowSteps),
      },
      'additionalProperties': false,
      'if': {
        'required': const ['flow'],
      },
      'then': {
        'required': const ['flow', 'steps'],
        'propertyNames': {'enum': _flowKeys},
      },
      'else': {
        'required': const ['feature', 'scenarios'],
        'propertyNames': {
          'not': {'enum': _flowKeys},
        },
      },
      'definitions': {
        'scenario': {
          'type': 'object',
          'properties': {
            'name': {'type': textTypes, 'description': msg.schemaScenarioName},
            'steps': ref('steps'),
            'tags': described(tags, msg.schemaTags),
            'platforms': described(platforms, msg.schemaPlatforms),
            'skip': {
              'type': ['boolean', 'string'],
              'description': msg.schemaSkip,
            },
            'given': described(ref('given'), msg.schemaGiven),
            'examples': {
              'type': 'array',
              'minItems': 1,
              'items': {
                'type': 'object',
                'additionalProperties': {
                  'type': ['string', 'number'],
                },
              },
              'description': msg.schemaExamples,
            },
            'app': described(ref('app'), msg.schemaApp),
          },
          'required': const ['name', 'steps'],
          'additionalProperties': false,
        },
        'given': _given(),
        'app': {
          'type': 'object',
          'properties': {
            'args': {
              'type': 'object',
              'propertyNames': {'minLength': 1},
              'additionalProperties': {
                'type': ['string', 'number', 'boolean'],
              },
              'description': msg.schemaAppArgs,
            },
          },
          'additionalProperties': false,
        },
        'steps': {'type': 'array', 'items': ref('step')},
        // Steps inside a control-flow step: an empty list does nothing, and
        // validate rejects it.
        'nestedSteps': {'type': 'array', 'items': ref('step'), 'minItems': 1},
        // A string is a step without a value, anything else a one-key map.
        // if/then/else (not anyOf) keeps editors from reporting a misspelled
        // map key as "must be one of the bare steps".
        'step': {
          'if': {'type': 'string'},
          'then': {'anyOf': bare},
          'else': {
            'type': 'object',
            'properties': valued,
            'minProperties': 1,
            'maxProperties': 1,
            'additionalProperties': false,
          },
        },
        'duration': {
          'type': 'string',
          'pattern': r'^\d+(\.\d+)?\s*(ms|s|m)$',
          'description': msg.schemaDuration,
        },
        'identifier': _identifiers(),
        'target': _target(),
        'nativeTarget': _nativeTarget(),
        'webTarget': _webTarget(),
      },
    };
  }

  /// Every identifier in the catalog, with its description.
  Json _identifiers() {
    final ids = [
      for (final e in catalog.entries)
        _const(
          e.name,
          e.category.isEmpty
              ? e.description
              : '${e.description} (${e.category})',
        ),
    ];
    // An empty `anyOf` is invalid; with no identifier nothing can match.
    return ids.isEmpty ? {'not': <String, Object?>{}} : {'anyOf': ids};
  }

  /// A Flutter element: an identifier, visible text, or the detailed form.
  Json _target() => {
    'anyOf': [
      ref('identifier'),
      {
        'type': 'string',
        // Snake_case strings are identifiers (ADR 0003), so they must be in
        // the catalog; anything else is visible text.
        'not': {'pattern': r'^[a-z][a-z0-9_]*$'},
        'description': msg.schemaVisibleText,
      },
      // A number is visible text as written (`tap: 2024`). It needs its own
      // branch: `pattern` ignores numbers, so the `not` above rejects them.
      {'type': 'number', 'description': msg.schemaVisibleText},
      {
        'type': 'object',
        'properties': {
          'id': ref('identifier'),
          'key': ref('identifier'),
          'text': {'type': textTypes, 'description': msg.schemaText},
          'textContains': {
            'type': textTypes,
            'description': msg.schemaTextContains,
          },
          'type': {
            'type': 'string',
            'pattern': r'^[A-Za-z$][\w$]*$',
            'description': msg.schemaType,
          },
          'within': ref('target'),
          'containing': ref('target'),
          'index': {'type': 'integer', 'minimum': 0},
        },
        'minProperties': 1,
        'additionalProperties': false,
      },
    ],
  };

  /// An element of OS UI. The short form is always visible text.
  Json _nativeTarget() {
    Json fields(Map<String, NativeParamKind>? known) => known == null
        ? {'type': 'object'}
        : {
            'type': 'object',
            'properties': {
              for (final e in known.entries) e.key: _kind(e.value),
            },
            'additionalProperties': false,
          };
    return {
      'anyOf': [
        {
          'type': ['string', 'number'],
          'description': msg.schemaNativeText,
        },
        {
          'type': 'object',
          'properties': {
            'text': {'type': textTypes, 'description': msg.schemaText},
            'textContains': {
              'type': textTypes,
              'description': msg.schemaTextContains,
            },
            'id': {'type': textTypes, 'description': msg.schemaNativeId},
            'index': {'type': 'integer', 'minimum': 0},
            'android': fields(patrol?.androidSelectorFields),
            'ios': fields(patrol?.iosSelectorFields),
          },
          'minProperties': 1,
          'additionalProperties': false,
        },
      ],
    };
  }

  /// An element of a web page, for `$.platform.web`. The short form is
  /// visible text.
  Json _webTarget() => {
    'anyOf': [
      {
        'type': ['string', 'number'],
        'description': msg.schemaWebText,
      },
      {
        'type': 'object',
        if (patrol case final api?) ...{
          'properties': {
            for (final e in api.webSelectorFields.entries)
              e.key: _kind(e.value),
          },
          'additionalProperties': false,
        },
        'minProperties': 1,
      },
    ],
  };

  Json _kind(NativeParamKind kind) => switch (kind) {
    NativeParamKind.string => {'type': textTypes},
    NativeParamKind.integer => {'type': 'integer'},
    NativeParamKind.decimal => {'type': 'number'},
    NativeParamKind.boolean => {'type': 'boolean'},
    NativeParamKind.duration => duration,
    NativeParamKind.mobileSelector ||
    NativeParamKind.androidSelector ||
    NativeParamKind.iosSelector => ref('nativeTarget'),
    NativeParamKind.webSelector => ref('webTarget'),
    NativeParamKind.stringList => {
      'type': 'array',
      'items': {'type': textTypes},
    },
  };

  /// `platform:`: a method name, or `{ method: arguments }`.
  Json _platform() {
    final api = patrol;
    if (api == null) {
      return {
        'anyOf': [
          {'type': 'string'},
          {'type': 'object', 'minProperties': 1, 'maxProperties': 1},
        ],
      };
    }
    // Each name with its definitions (one per automator that has it, with
    // its own arguments) and the platforms it is limited to, if any.
    final methods = <String, (List<NativeMethod>, String?)>{};
    for (final m in api.mobile.values) {
      methods[m.name] = ([m], null);
    }
    for (final (platform, map) in [
      ('android', api.android),
      ('ios', api.ios),
    ]) {
      for (final m in map.values) {
        if (api.mobile.containsKey(m.name)) continue;
        final other = methods[m.name];
        // In both but not in $.platform.mobile: one platform at a time.
        methods[m.name] = other == null
            ? ([m], platform)
            : ([...other.$1, m], 'android / ios');
      }
    }
    for (final (platform, map) in [('web', api.web), ('macos', api.macos)]) {
      for (final m in map.values) {
        final other = methods[m.name];
        methods[m.name] = other == null
            ? ([m], platform)
            : ([...other.$1, m], '${other.$2 ?? 'android / ios'} / $platform');
      }
    }
    final names = methods.keys.toList()..sort();
    String? describe(String n) {
      final (defs, only) = methods[n]!;
      final text = defs.first.description;
      if (only == null) return text;
      final prefix = msg.schemaPlatformOnly(only);
      return text == null ? prefix : '$prefix $text';
    }

    Json args(NativeMethod m) {
      final map = {
        'type': 'object',
        'properties': {for (final p in m.params) p.name: _kind(p.kind)},
        'required': [
          for (final p in m.params)
            if (p.required) p.name,
        ],
        'additionalProperties': false,
      };
      final positional = m.positional;
      if (positional.length != 1) return map;
      return {
        'anyOf': [_kind(positional.single.kind), map],
      };
    }

    Json argsOf(List<NativeMethod> defs) => defs.length == 1
        ? args(defs.single)
        : {
            'anyOf': [
              for (final m in defs)
                if (m.params.isNotEmpty) args(m),
            ],
          };

    return {
      'anyOf': [
        for (final n in names)
          if (methods[n]!.$1.any((m) => !m.params.any((p) => p.required)))
            _const(n, describe(n)),
        {
          'type': 'object',
          'properties': {
            for (final n in names)
              if (methods[n]!.$1.any((m) => m.params.isNotEmpty))
                n: described(argsOf(methods[n]!.$1), describe(n)),
          },
          'minProperties': 1,
          'maxProperties': 1,
          'additionalProperties': false,
        },
      ],
    };
  }

  /// `given:`: a preset name, or a list of them.
  Json _given() {
    final presets = dart.presets.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final name = presets.isEmpty
        ? {'type': 'string'}
        : {
            'anyOf': [for (final p in presets) _const(p.name, p.description)],
          };
    return {
      'anyOf': [
        name,
        {'type': 'array', 'items': name},
      ],
    };
  }

  static const _flowKeys = ['flow', 'description', 'params', 'steps'];

  /// `include:`: a flow name, or `{ flow, ...arguments }`.
  Json _include() {
    final all = flows.flows.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    if (all.isEmpty) {
      return {
        'anyOf': [
          {'type': 'string'},
          {
            'type': 'object',
            'properties': {
              'flow': {'type': 'string'},
            },
            'required': const ['flow'],
          },
        ],
      };
    }
    return {
      'anyOf': [
        for (final f in all)
          if (f.params.isEmpty) _const(f.name, f.description),
        for (final f in all)
          {
            'type': 'object',
            'properties': {
              'flow': _const(f.name, f.description),
              for (final p in f.params) p: {'type': textTypes},
            },
            'required': ['flow', ...f.params],
            'additionalProperties': false,
          },
      ],
    };
  }

  /// `step:`: a custom step name, or `{ name, ...arguments }`.
  Json _customStep() {
    final steps = dart.steps.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    if (steps.isEmpty) return {'type': 'string'};
    return {
      'anyOf': [
        for (final s in steps)
          if (!s.parameters.any((p) => p.required))
            _const(s.name, s.description),
        for (final s in steps)
          {
            'type': 'object',
            'properties': {
              'name': _const(s.name, s.description),
              for (final p in s.parameters) p.name: _dartType(p.type),
            },
            'required': [
              'name',
              for (final p in s.parameters)
                if (p.required) p.name,
            ],
            'additionalProperties': false,
          },
      ],
    };
  }

  Json _dartType(String type) {
    final list = RegExp(r'^List<(.+)>$').firstMatch(type);
    if (list != null) {
      return {'type': 'array', 'items': _dartType(list.group(1)!)};
    }
    return switch (type) {
      'String' => {'type': textTypes},
      'int' => {'type': 'integer'},
      'double' || 'num' => {'type': 'number'},
      'bool' => {'type': 'boolean'},
      'Duration' => duration,
      _ => <String, Object?>{},
    };
  }
}

/// The schema as written to [schemaPath]: stable key order, two-space
/// indentation and a trailing newline, so the file only changes when its
/// content does.
String encodeSchema(Json schema) =>
    '${const JsonEncoder.withIndent('  ').convert(schema)}\n';

/// `.vscode/settings.json` content that associates the schema with the
/// scenario and flow files of [config].
Json vscodeSettings(ScenarioPatrolConfig config) => {
  'yaml.schemas': {
    schemaPath: [
      '${config.scenarios}/**/*.yaml',
      '${config.scenarios}/**/*.yml',
      '${config.flows}/**/*.yaml',
      '${config.flows}/**/*.yml',
    ],
  },
};
