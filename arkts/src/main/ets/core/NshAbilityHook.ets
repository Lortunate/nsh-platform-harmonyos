import { AbilityConstant, common, Want } from "@kit.AbilityKit";

/**
 * Lifecycle hook invoked by generated `EntryAbility` when declared in
 * `nsh.json` `"harmonyos.abilityHooks"` or crate `[package.metadata.nsh.harmonyos]`.
 */
export interface NshAbilityHook {
  onCreate?: (
    context: common.UIAbilityContext,
    want: Want,
    launchParam: AbilityConstant.LaunchParam,
  ) => void;
  onNewWant?: (
    context: common.UIAbilityContext,
    want: Want,
    launchParam: AbilityConstant.LaunchParam,
  ) => void;
  onForeground?: (context: common.UIAbilityContext) => void;
  onBackground?: (context: common.UIAbilityContext) => void;
  onDestroy?: (context: common.UIAbilityContext) => void;
}
