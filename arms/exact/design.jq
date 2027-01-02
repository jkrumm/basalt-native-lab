# tokens/out/themes.json as the app's Forma design: one colour token per role. Light and dark follow the scheme; the two
# contrast sets are the `increased` mode, because a design may not name the system's own contrast; the accent presets are
# the `accent` mode.
(.sets | map({key: .id, value: .roles}) | from_entries) as $sets
| ($sets.light | [keys_unsorted[] | select(startswith("accent.") | not)]) as $roles
| (reduce ($sets.light | keys_unsorted[] | select(startswith("accent.")) | split(".")[1]) as $a
    ([]; if index([$a]) then . else . + [$a] end)) as $accents
# The key under which a preset replaces a role: `brand-fill` is brand.brand-fill, `chart-1` viz.chart-1.
| def key: split(".")[1];
  def pair($light; $dark; $role; $a):
    "light-dark(\($sets[$light]["accent.\($a).\($role | key)"] // $sets[$light][$role]), \($sets[$dark]["accent.\($a).\($role | key)"] // $sets[$dark][$role]))";
  def token($name; $role):
    "  \($name) = \(pair("light"; "dark"; $role; ""))",
    "    when increased=on: \(pair("light-contrast"; "dark-contrast"; $role; ""))",
    ($accents[] as $a
      | select(any($sets[]; has("accent.\($a).\($role | key)")))
      | "    when accent=\($a): \(pair("light"; "dark"; $role; $a))",
        "    when increased=on accent=\($a): \(pair("light-contrast"; "dark-contrast"; $role; $a))");
  "forma basalt\n\n// Generated from tokens/out/themes.json by make exact-design. Not edited by hand.\n\naxes\n  increased = off | on\n  accent = \(["blue"] + $accents | join(" | "))\n\ntheme",
  ($roles[] as $r | token($r; $r))
