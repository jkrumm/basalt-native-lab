// R1, R2, R4: one chapter as native selectable text, tables and highlighted code included.
import { memo } from 'react';
import { Linking, View } from 'react-native';
import { EnrichedMarkdownText, type MarkdownStyle } from 'react-native-enriched-markdown';
import { useCSSVariable } from 'uniwind';

/** The basalt roles as the renderer's colors. */
export function useMarkdownStyle(): MarkdownStyle {
  const [ink, muted, faint, inset, card, brand, c1, c2, c3, c4] = useCSSVariable([
    '--color-ink-ink',
    '--color-ink-ink-muted',
    '--color-ink-ink-faint',
    '--color-surface-inset',
    '--color-surface-card',
    '--color-brand-brand',
    '--color-viz-chart-1',
    '--color-viz-chart-2',
    '--color-viz-chart-3',
    '--color-viz-chart-4',
  ]).map(String);
  const text = { color: ink };
  return {
    paragraph: text,
    h1: text,
    h2: text,
    h3: text,
    h4: text,
    h5: text,
    h6: text,
    list: { color: ink, bulletColor: muted, markerColor: muted },
    blockquote: { color: muted, borderColor: faint, backgroundColor: inset },
    table: { color: ink, borderColor: faint, headerBackgroundColor: inset, rowEvenBackgroundColor: card, rowOddBackgroundColor: card },
    code: { color: ink, backgroundColor: inset, borderColor: inset },
    link: { color: brand },
    codeBlock: {
      color: ink,
      backgroundColor: inset,
      borderColor: inset,
      syntaxColors: {
        keyword: c1,
        string: c2,
        number: c3,
        constant: c3,
        function: c4,
        type: c4,
        comment: muted,
        punctuation: muted,
        operator: muted,
        variable: ink,
        property: ink,
      },
    },
  };
}

/** The book's links between its own pages lead nowhere here. */
const openLink = ({ url }: { url: string }) => {
  if (/^https?:/.test(url)) void Linking.openURL(url);
};

export const Chapter = memo(function Chapter({
  markdown,
  markdownStyle,
  onDrawn,
}: {
  markdown: string;
  markdownStyle: MarkdownStyle;
  onDrawn?: () => void;
}) {
  return (
    <View className="px-4 py-2" onLayout={onDrawn}>
      <EnrichedMarkdownText
        flavor="github"
        selectable
        markdown={markdown}
        markdownStyle={markdownStyle}
        onLinkPress={openLink}
      />
    </View>
  );
});
