{ pkgs, config, ... }:

{
  # Initializes Emacs with org-mode so we can tangle the main config
  ".emacs.d/init.el" = {
    text = builtins.readFile ../shared/config/emacs/init.el;
  };

  # dcg (destructive command guard) user policy overrides
  ".config/dcg/config.toml".source = ../shared/config/dcg/config.toml;
}
