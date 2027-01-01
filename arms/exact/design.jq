# tokens/out/themes.json as the app's Forma design: one colour token per role. Light and dark follow the scheme; the two
# contrast sets are the `increased` mode, because a design may not name the system's own contrast.
(.sets | map({key: .id, value: .roles}) | from_entries) as $sets
| "forma basalt\n\n// Generated from tokens/out/themes.json by make exact-design. Not edited by hand.\n\naxes\n  increased = off | on\n\ntheme",
  ($sets.light | keys_unsorted[] |
    "  \(.) = light-dark(\($sets.light[.]), \($sets.dark[.]))",
    "    when increased=on: light-dark(\($sets["light-contrast"][.]), \($sets["dark-contrast"][.]))")
