{
  user,
  config,
  pkgs,
  ...
}:

let
  xdg_dataHome = "${config.users.users.${user}.home}/.local/share";
in
{

  # Replaces Home Manager's own .zprofile, so login shells (every tmux pane) do not load
  # the session variables it sets: EDITOR, VISUAL, ANDROID_HOME, JAVA_HOME, ... Delete this
  # entry to give them those. Homebrew's variables come from config/zsh/init.zsh.
  ".zprofile".text = "";

  # Raycast script so that "Run Emacs" is available and uses Emacs daemon
  "${xdg_dataHome}/bin/emacsclient" = {
    executable = true;
    text = ''
      #!/bin/zsh
      #
      # Required parameters:
      # @raycast.schemaVersion 1
      # @raycast.title Run Emacs
      # @raycast.mode silent
      #
      # Optional parameters:
      # @raycast.packageName Emacs
      # @raycast.icon ${xdg_dataHome}/img/icons/Emacs.icns
      # @raycast.iconDark ${xdg_dataHome}/img/icons/Emacs.icns

      if [[ $1 = "-t" ]]; then
        # Terminal mode
        ${pkgs.emacs}/bin/emacsclient -t $@
      else
        # GUI mode
        ${pkgs.emacs}/bin/emacsclient -c -n $@
      fi
    '';
  };
}
