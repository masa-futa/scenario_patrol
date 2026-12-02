import 'clear.dart';
import 'custom_step.dart';
import 'enter_text.dart';
import 'launch.dart';
import 'log.dart';
import 'long_press.dart';
import 'not_see.dart';
import 'permission.dart';
import 'pull_to_refresh.dart';
import 'pump.dart';
import 'pump_and_settle.dart';
import 'screenshot.dart';
import 'scroll_to.dart';
import 'see.dart';
import 'see_count.dart';
import 'see_text.dart';
import 'step_definition.dart';
import 'swipe.dart';
import 'tap.dart';
import 'wait_gone.dart';
import 'wait_until_exists.dart';
import 'wait_until_visible.dart';

/// Built-in steps available in this version, by YAML name.
final Map<String, StepDefinition> builtInSteps = {
  for (final step in const <StepDefinition>[
    LaunchDefinition(),
    TapDefinition(),
    LongPressDefinition(),
    EnterTextDefinition(),
    ClearDefinition(),
    ScrollToDefinition(),
    SwipeDefinition(),
    PullToRefreshDefinition(),
    SeeDefinition(),
    NotSeeDefinition(),
    SeeCountDefinition(),
    SeeTextDefinition(),
    WaitUntilVisibleDefinition(),
    WaitUntilExistsDefinition(),
    WaitGoneDefinition(),
    PumpAndSettleDefinition(),
    PumpDefinition(),
    PermissionDefinition(),
    ScreenshotDefinition(),
    LogDefinition(),
    CustomStepDefinition(),
  ])
    step.name: step,
};

/// Steps in the catalog that arrive in a later version, with that version,
/// so validation can say "not yet" instead of "unknown".
const Map<String, String> plannedSteps = {
  'nativeTap': 'v0.2',
  'nativeEnterText': 'v0.2',
  'openUrl': 'v0.2',
  'pressHome': 'v0.2',
  'pressBack': 'v0.2',
  'platform': 'v0.2',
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
