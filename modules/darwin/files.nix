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

      if [[ $1 = "-t" || $1 = "-c" ]]; then
        # Called as $EDITOR (-t) or $VISUAL (-c): wait for the edit. With -n, a program
        # like crontab -e would read the file back before anything was changed.
        ${pkgs.emacs}/bin/emacsclient $@
      else
        # GUI mode
        ${pkgs.emacs}/bin/emacsclient -c -n $@
      fi
    '';
  };
}
