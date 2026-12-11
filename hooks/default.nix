# Each hook as a command, with what it needs on its PATH. treefmt is not
# here: each repository's wrapper carries its own treefmt.nix, so
# treefmt-check runs the one the dev shell puts on PATH.
{
  cocogitto,
  gawk,
  gitMinimal,
  gnugrep,
  taplo,
  typos,
  writeShellApplication,
}:
{
  ai-disclosure = writeShellApplication {
    name = "ai-disclosure";
    runtimeInputs = [
      gitMinimal
      gnugrep
      taplo
    ];
    text = builtins.readFile ./ai-disclosure.sh;
  };

  ascii-only = writeShellApplication {
    name = "ascii-only";
    runtimeInputs = [
      gawk
      gnugrep
      taplo
    ];
    text = builtins.readFile ./ascii-only.sh;
  };

  commit-msg-length = writeShellApplication {
    name = "commit-msg-length";
    runtimeInputs = [ gawk ];
    text = ''exec awk -f ${./commit-msg-length.awk} "$@"'';
  };

  treefmt-check = writeShellApplication {
    name = "treefmt-check";
    runtimeInputs = [ gnugrep ];
    text = builtins.readFile ./treefmt-check.sh;
  };

  # As nixpkgs has them: cog.toml and typos.toml are all their
  # configuration.
  inherit cocogitto typos;
}
