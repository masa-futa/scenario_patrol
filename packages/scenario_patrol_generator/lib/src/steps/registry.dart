import 'clear.dart';
import 'custom_step.dart';
import 'enter_text.dart';
import 'if_visible.dart';
import 'go_back.dart';
import 'include.dart';
import 'launch.dart';
import 'log.dart';
import 'long_press.dart';
import 'native_enter_text.dart';
import 'native_tap.dart';
import 'not_see.dart';
import 'on_platform.dart';
import 'open_url.dart';
import 'optional.dart';
import 'permission.dart';
import 'platform_step.dart';
import 'press_back.dart';
import 'press_home.dart';
import 'pull_to_refresh.dart';
import 'pump.dart';
import 'pump_and_settle.dart';
import 'repeat.dart';
import 'screenshot.dart';
import 'scroll_to.dart';
import 'see.dart';
import 'see_count.dart';
import 'see_enabled.dart';
import 'see_text.dart';
import 'step_definition.dart';
import 'swipe.dart';
import 'tap.dart';
import 'wait_until_gone.dart';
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
    GoBackDefinition(),
    SeeDefinition(),
    NotSeeDefinition(),
    SeeCountDefinition(),
    SeeTextDefinition(),
    SeeEnabledDefinition(enabled: true),
    SeeEnabledDefinition(enabled: false),
    WaitUntilVisibleDefinition(),
    WaitUntilExistsDefinition(),
    WaitUntilGoneDefinition(),
    PumpAndSettleDefinition(),
    PumpDefinition(),
    PermissionDefinition(),
    NativeTapDefinition(),
    NativeEnterTextDefinition(),
    OpenUrlDefinition(),
    PressHomeDefinition(),
    PressBackDefinition(),
    PlatformStepDefinition(),
    ScreenshotDefinition(),
    LogDefinition(),
    RepeatDefinition(),
    IfVisibleDefinition(),
    OnPlatformDefinition(),
    OptionalDefinition(),
    CustomStepDefinition(),
    IncludeDefinition(),
  ])
    step.name: step,
};

/// Steps in the catalog that arrive in a later version, with that version,
/// so validation can say "not yet" instead of "unknown".
const Map<String, String> plannedSteps = {};

/// Steps renamed before 1.0, by old name, with the name to use instead.
/// Validation names the new step rather than suggesting close names.
const Map<String, String> renamedSteps = {'waitGone': 'waitUntilGone'};

/// Names custom steps must not use.
Set<String> get reservedStepNames => {
  ...builtInSteps.keys,
  ...plannedSteps.keys,
  ...renamedSteps.keys,
};
