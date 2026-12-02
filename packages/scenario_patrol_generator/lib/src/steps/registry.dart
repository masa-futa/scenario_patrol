import 'custom_step.dart';
import 'enter_text.dart';
import 'launch.dart';
import 'not_see.dart';
import 'permission.dart';
import 'pump_and_settle.dart';
import 'scroll_to.dart';
import 'see.dart';
import 'step_definition.dart';
import 'tap.dart';
import 'wait_until_visible.dart';

/// Built-in steps available in this version, by YAML name.
final Map<String, StepDefinition> builtInSteps = {
  for (final step in const <StepDefinition>[
    LaunchDefinition(),
    TapDefinition(),
    EnterTextDefinition(),
    ScrollToDefinition(),
    SeeDefinition(),
    NotSeeDefinition(),
    WaitUntilVisibleDefinition(),
    PumpAndSettleDefinition(),
    PermissionDefinition(),
    CustomStepDefinition(),
  ])
    step.name: step,
};

/// Steps in the catalog that arrive in a later version, with that version,
/// so validation can say "not yet" instead of "unknown".
const Map<String, String> plannedSteps = {
  'longPress': 'v0.2',
  'clear': 'v0.2',
  'swipe': 'v0.2',
  'pullToRefresh': 'v0.2',
  'seeCount': 'v0.2',
  'seeText': 'v0.2',
  'waitUntilExists': 'v0.2',
  'waitGone': 'v0.2',
  'pump': 'v0.2',
  'nativeTap': 'v0.2',
  'nativeEnterText': 'v0.2',
  'openUrl': 'v0.2',
  'pressHome': 'v0.2',
  'pressBack': 'v0.2',
  'platform': 'v0.2',
  'screenshot': 'v0.2',
  'log': 'v0.2',
  'include': 'v0.3',
  'repeat': 'v0.3',
  'ifVisible': 'v0.3',
  'onPlatform': 'v0.3',
  'optional': 'v0.3',
};

/// Names custom steps must not use.
Set<String> get reservedStepNames => {
  ...builtInSteps.keys,
  ...plannedSteps.keys,
};
