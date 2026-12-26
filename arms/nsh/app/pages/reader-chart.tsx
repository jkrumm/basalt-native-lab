// R3: the series as nsh's own line chart with its axes. A pointer reads a day out on the Mac (nsh reports no hover on a
// touch screen), a finger held or dragged sideways on the iPhone.
import { platform, signal, Text, View } from "nsh";
import { Line, Plot, PlotAxis } from "nsh/base/plot";
import type { SeriesPoint } from "lab-nsh";
import { react } from "../store";

/** The room of the y labels left of the plot. */
const AXIS = 40;

const month = (date: string) => ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][Number(date.slice(5, 7)) - 1];

export function SeriesChart(props: { days: SeriesPoint[] }) {
  const at = signal<number | null>(null);
  let width = 0;
  const read = () => {
    const index = at();
    return index === null ? undefined : props.days[index];
  };
  const point = (index: number | null) => {
    if (index !== at()) react(() => at.set(index));
  };
  /** The day under a finger `x` points into the plot. */
  const touch = (x: number) => {
    const last = props.days.length - 1;
    if (width > 0 && last >= 0) point(Math.max(0, Math.min(last, Math.round((x / width) * last))));
  };
  /** Every other month, so the labels keep apart on the iPhone. */
  const ticks = () => props.days.flatMap(({ date }, index) => (date.endsWith("-01") && Number(date.slice(5, 7)) % 2 ? [index] : []));
  return (
    <View testID="reader-chart" class="gap-1 px-4 pt-3 pb-1">
      <Text testID="reader-readout" class="text-sm text-muted-foreground tabular-nums">
        {read() ? `${read()!.date}  ${read()!.value.toFixed(2)}` : platform.desktop ? "Point at the chart to read a day" : "Hold the chart to read a day"}
      </Text>
      <View
        class="pb-6"
        style={{ paddingLeft: AXIS }}
        {...(platform.desktop
          ? {}
          : {
              panActivation: { activeOffsetX: 10, failOffsetY: 10 },
              onResponderGrant: (e) => touch(e.locationX - AXIS),
              onResponderMove: (e) => touch(e.locationX - AXIS),
              onResponderRelease: () => point(null),
              onResponderTerminate: () => point(null),
              onLongPress: (e) => touch(e.position.x - AXIS),
              onPressUp: () => point(null),
            })}
      >
        <Plot
          testID="reader-plot"
          data={props.days}
          y="value"
          accessibilityLabel={`Line chart of ${props.days.length} days`}
          accessibilityValue={{ text: read() ? `${read()!.date}, ${read()!.value.toFixed(2)}` : "" }}
          onHoverChange={({ index }) => point(index)}
          onLayout={(e) => (width = e.bounds.size.width)}
          crossLineClass="w-px h-full bg-border"
          dotClass="size-2.5 rounded-full border-2 border-background bg-primary"
          class="h-40"
        >
          <Line curve="linear" class="stroke-primary stroke-2" />
          <PlotAxis placement="left" labelClass="pr-2 text-xs text-muted-foreground tabular-nums" />
          <PlotAxis
            tickValues={ticks()}
            format={(index: number) => month(props.days[index]?.date ?? "")}
            labelClass="pt-1 text-xs text-muted-foreground"
          />
        </Plot>
      </View>
    </View>
  );
}
