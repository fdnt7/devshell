# What this repository adds to the formatting devshell gives every project
# (mdformat, nixfmt, shfmt for .envrc, taplo).
{
  programs = {
    # Tables and the rest of GitHub's Markdown, which mdformat would mangle,
    # and footnotes, which it would escape
    mdformat.plugins = ps: [
      ps.mdformat-gfm
      ps.mdformat-footnote
    ];
    shfmt.includes = [ "*.sh" ];
    yamlfmt.enable = true;
  };

  # No awk formatter keeps comments where they are
  settings.global.excludes = [ "*.awk" ];
}
