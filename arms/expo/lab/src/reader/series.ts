// R3: the core's daily points as chart rows. Pure, so it is tested without the app.
export type Day = { day: number; value: number };

export function parseSeries(points: readonly { date: string; value: number }[]): Day[] {
  return points.map(({ date, value }) => {
    const day = Date.parse(`${date}T00:00:00Z`);
    if (Number.isNaN(day)) throw new Error(`series: bad date ${date}`);
    return { day, value };
  });
}

export const monthLabel = (day: number) => new Date(day).toLocaleDateString('en-US', { month: 'short', timeZone: 'UTC' });
export const dayLabel = (day: number) => new Date(day).toISOString().slice(0, 10);
