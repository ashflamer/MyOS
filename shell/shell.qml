//@ pragma IconTheme WhiteSur-dark
//@ pragma AppId myos-shell
//@ pragma DefaultEnv QS_NO_RELOAD_POPUP = 1
import Quickshell

ShellRoot {
    Variants { model: Quickshell.screens; Clock {} }
    Variants { model: Quickshell.screens; Dock {} }
    Switcher {}
}
