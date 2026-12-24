HIDDEN_INTROS: dict[str, str] = {
    "plugin-not-enabled": (
        "Hidden: the owning plugin is installed but an `enabledPlugins` "
        "entry sets it to false, so none of its skills load."
    ),
    "settings-file-rejected": (
        "Hidden: the owning plugin is named only in a settings file whose "
        "`enabledPlugins` holds a non-Boolean value, so Claude Code skips every "
        "entry in that block and none of its skills load."
    ),
}

HIDDEN_REMEDIES: dict[str, str] = {
    "plugin-not-enabled": (
        "enable the hidden plugins in the scope that disables them, or "
        "leave them off on purpose"
    ),
    "settings-file-rejected": (
        "make every `enabledPlugins` value true or false in the settings "
        "files named under Reachability"
    ),
}
