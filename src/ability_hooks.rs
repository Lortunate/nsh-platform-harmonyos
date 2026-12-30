//! Renders `EntryAbility.ets` lifecycle hook wiring for `harmonyos.abilityHooks`.
//!
//! Kept free of host CLI dependencies so integration tests in `tests/ohos/`
//! execute the exact rendered ArkTS output produced by `project::write`.

/// Splits `"<module>"` or `"<module>#<exportName>"` into `(module_path, export_name)`,
/// treating `"#default"` identically to a bare default import.
pub(crate) fn split_module_specifier(spec: &str) -> (&str, Option<&str>) {
    match spec.split_once('#') {
        Some((module_path, "default")) => (module_path, None),
        Some((module_path, export_name)) => (module_path, Some(export_name)),
        None => (spec, None),
    }
}

fn json_text(value: &str) -> String {
    let quoted = serde_json::to_string(value).unwrap_or_default();
    quoted[1..quoted.len() - 1].to_owned()
}

/// Formats an ArkTS import line for a default or named module export specifier.
pub(crate) fn format_module_import(local_ident: &str, spec: &str) -> String {
    let (module_path, export_name) = split_module_specifier(spec);
    let escaped = json_text(module_path);
    match export_name {
        Some(export) => format!("import {{ {export} as {local_ident} }} from \"{escaped}\";\n"),
        None => format!("import {local_ident} from \"{escaped}\";\n"),
    }
}

#[derive(Debug, Default, PartialEq, Eq)]
pub(crate) struct RenderedAbilityHooks {
    pub(crate) imports: String,
    pub(crate) on_create: String,
    pub(crate) on_new_want: String,
    pub(crate) on_foreground: String,
    pub(crate) on_background: String,
    pub(crate) on_destroy: String,
}

pub(crate) fn render_entry_ability_hooks(hooks: &[String]) -> RenderedAbilityHooks {
    if hooks.is_empty() {
        return RenderedAbilityHooks::default();
    }
    let mut rendered = RenderedAbilityHooks::default();
    for (idx, spec) in hooks.iter().enumerate() {
        let ident = format!("abilityHook{idx}");
        rendered.imports.push('\n');
        rendered
            .imports
            .push_str(format_module_import(&ident, spec).trim_end_matches('\n'));
        rendered.on_create.push_str(&format!(
            "\n    runAbilityHook(\"onCreate\", (): void => {{\n      {ident}.onCreate?.(this.context, want, launchParam);\n    }});"
        ));
        rendered.on_new_want.push_str(&format!(
            "\n    runAbilityHook(\"onNewWant\", (): void => {{\n      {ident}.onNewWant?.(this.context, want, launchParam);\n    }});"
        ));
        rendered.on_foreground.push_str(&format!(
            "    runAbilityHook(\"onForeground\", (): void => {{\n      {ident}.onForeground?.(this.context);\n    }});\n"
        ));
        rendered.on_background.push_str(&format!(
            "    runAbilityHook(\"onBackground\", (): void => {{\n      {ident}.onBackground?.(this.context);\n    }});\n"
        ));
    }
    for idx in (0..hooks.len()).rev() {
        let ident = format!("abilityHook{idx}");
        rendered.on_destroy.push_str(&format!(
            "    runAbilityHook(\"onDestroy\", (): void => {{\n      {ident}.onDestroy?.(this.context);\n    }});\n"
        ));
    }
    rendered.imports.push_str(
        "\n\nfunction runAbilityHook(phase: string, fn: () => void): void {\n\
         \x20 try {\n\
         \x20   fn();\n\
         \x20 } catch (error) {\n\
         \x20   console.warn(`NSH ability hook ${phase} failed: ${String(error)}`);\n\
         \x20 }\n\
         }",
    );
    rendered
}

/// Renders `template/entry/src/main/ets/entryability/EntryAbility.ets` with push
/// and `harmonyos.abilityHooks` placeholders substituted.
pub(crate) fn render_entry_ability(
    template: &str,
    hooks: &[String],
    entry_handles_push: bool,
) -> String {
    let push_ability_import = if entry_handles_push {
        "\n  onPushAbilityCreate,"
    } else {
        ""
    };
    let on_push_ability_create = if entry_handles_push {
        "\n    onPushAbilityCreate(this);"
    } else {
        ""
    };
    let rendered = render_entry_ability_hooks(hooks);
    let substitutions = [
        ("{{pushAbilityImport}}", push_ability_import),
        ("{{onPushAbilityCreate}}", on_push_ability_create),
        ("{{abilityHookImports}}", rendered.imports.as_str()),
        ("{{onAbilityHooksCreate}}", rendered.on_create.as_str()),
        ("{{onAbilityHooksNewWant}}", rendered.on_new_want.as_str()),
        (
            "{{onAbilityHooksForeground}}",
            rendered.on_foreground.as_str(),
        ),
        (
            "{{onAbilityHooksBackground}}",
            rendered.on_background.as_str(),
        ),
        ("{{onAbilityHooksDestroy}}", rendered.on_destroy.as_str()),
    ];
    let mut out = String::with_capacity(template.len() + 256);
    let mut rest = template;
    while let Some(open) = rest.find("{{") {
        out.push_str(&rest[..open]);
        let after_open = &rest[open..];
        if let Some(close) = after_open.find("}}") {
            let token = &after_open[..close + 2];
            if let Some((_, value)) = substitutions.iter().find(|(k, _)| *k == token) {
                out.push_str(value);
            } else {
                out.push_str(token);
            }
            rest = &after_open[close + 2..];
        } else {
            out.push_str(after_open);
            return out;
        }
    }
    out.push_str(rest);
    out
}
