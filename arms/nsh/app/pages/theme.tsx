// T1 to T3, T5 and T6: the controls in a floating Surface (T4) over a preview of every colour role and the type scale.
import { colorScheme, type JSX, platform, safeArea, Scroll, signal, Text, token, View } from "nsh";
import { Button } from "nsh/base";
import { largeText } from "../components/large-text";
import { Surface } from "../components/Surface";
import { announceReady, react } from "../store";
import {
  accent,
  contrast,
  density,
  glass,
  increased,
  scheme,
  setAccent,
  setContrast,
  setDensity,
  setGlass,
  setScheme,
} from "../theme";
import { ACCENTS, colors, ROLES, setId, TYPE_SCALE } from "../tokens";

/** The Mac keeps a segment's width, so a control stays where the drivers click it; the iPhone shares the row. */
const SEGMENT = platform.desktop ? "w-24" : "flex-1";

const title = (value: string) => value[0].toUpperCase() + value.slice(1);

function Row(props: { label: string; children: JSX.Element }) {
  return (
    <View class={largeText() ? "gap-1" : "min-h-(--control-h) flex-row items-center gap-1"}>
      <Text class={largeText() ? "text-sm text-ink-ink" : "w-20 text-sm text-ink-ink"}>{props.label}</Text>
      <View class={largeText() ? "flex-row flex-wrap gap-1" : "flex-1 flex-row items-center gap-1"}>{props.children}</View>
    </View>
  );
}

function Segments<T extends string>(props: {
  name: string;
  values: readonly T[];
  selected: () => T;
  select: (value: T) => void;
}) {
  return (
    <Row label={title(props.name)}>
      {props.values.map((value) => (
        <Button
          testID={`theme-${props.name}-${value}`}
          accessibilityLabel={`${title(props.name)} ${value}`}
          accessibilityState={{ selected: props.selected() === value }}
          onPress={() => react(() => props.select(value))}
          class={`min-h-(--control-h) items-center justify-center rounded-md active:opacity-70 ${largeText() ? "grow px-2" : SEGMENT}`}
          classList={{ "bg-primary": props.selected() === value, "bg-surface-inset": props.selected() !== value }}
        >
          <Text class="text-sm" classList={{ "text-primary-foreground": props.selected() === value, "text-ink-ink": props.selected() !== value }}>
            {title(value)}
          </Text>
        </Button>
      ))}
    </Row>
  );
}

/** T3: a swatch per preset, in the colour it would give the set on show. */
function Accents() {
  const fill = (id: string) => colors(setId(colorScheme() === "dark", increased()), id)["brand.brand-fill"];
  return (
    <Row label="Accent">
      {ACCENTS.map((id) => (
        <Button
          testID={`theme-accent-${id}`}
          accessibilityLabel={`Accent ${id}`}
          accessibilityState={{ selected: accent() === id }}
          onPress={() => react(() => setAccent(id))}
          class={`h-(--control-h) items-center justify-center active:opacity-70 ${platform.desktop ? "w-10" : "flex-1"}`}
        >
          <View class="size-6 rounded-full border-ink-ink" classList={{ "border-2": accent() === id }} style={{ backgroundColor: fill(id) }} />
        </Button>
      ))}
    </Row>
  );
}

function Controls() {
  return (
    <View class="gap-1">
      <Segments name="scheme" values={["light", "dark", "system"]} selected={scheme} select={setScheme} />
      <Segments name="contrast" values={["on", "off", "system"]} selected={contrast} select={setContrast} />
      <Accents />
      <Segments name="glass" values={["on", "solid"]} selected={glass} select={setGlass} />
      <Segments name="density" values={["compact", "regular"]} selected={density} select={setDensity} />
    </View>
  );
}

/** T6. */
function Preview() {
  return (
    <View class="gap-4 px-6 pt-4 pb-6">
      <Text role="header" class="text-lg font-semibold text-ink-ink">
        Theme
      </Text>
      <View class="flex-row flex-wrap">
        {ROLES.map((role) => (
          <View class={`min-h-(--control-h) flex-row items-center gap-2 ${largeText() ? "w-full" : platform.desktop ? "w-1/4" : "w-1/2"}`}>
            <View
              testID={`theme-role-${role}`}
              class="size-5 rounded-sm border border-border"
              style={{ backgroundColor: token(role.replaceAll(".", "-") as "background") }}
            />
            <Text class="flex-1 text-xs text-ink-ink">{role}</Text>
          </View>
        ))}
      </View>
      <Text role="header" class="text-lg font-semibold text-ink-ink">
        Type scale
      </Text>
      {TYPE_SCALE.map(({ id, size, lineHeight }) => (
        <Text testID={`theme-type-${id}`} class="text-ink-ink" style={{ fontSize: size, lineHeight }}>
          {`${id}, ${size} pt`}
        </Text>
      ))}
    </View>
  );
}

function Panel() {
  return (
    <Surface testID="theme-controls" class="rounded-2xl border border-border p-3" fill="bg-surface-raised">
      <Controls />
    </Surface>
  );
}

export function Theme() {
  announceReady("theme");
  // The panel floats over the preview, so the preview starts under it.
  const panel = signal(0);
  return (
    <View testID="page-theme" class="flex-1 bg-background">
      <Scroll testID="theme-preview" class="flex-1">
        {/* With large text the controls are too tall to float over anything: they scroll with the preview. */}
        <If when={largeText()}>
          <View class="p-3">
            <Panel />
          </View>
        </If>
        <View style={{ height: largeText() ? 0 : panel() }} />
        <Preview />
        <View style={{ height: platform.desktop ? 0 : safeArea().bottom + 49 }} />
      </Scroll>
      <If when={!largeText()}>
        <View class="absolute inset-x-0 top-0 p-3" onLayout={({ bounds }) => panel.set(bounds.size.height)}>
          <Panel />
        </View>
      </If>
    </View>
  );
}
