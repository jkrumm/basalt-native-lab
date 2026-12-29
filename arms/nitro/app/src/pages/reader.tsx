// SPEC R1 to R6: the chart, then the corpus as the rows of one list; find and contents drive it.
import { useNavigation } from '@react-navigation/core'
import { labStore } from 'app-labnative'
import type { StackNavigationProp } from 'nitro-ui-navigation'
import { List, ListDataSource, processColor, Text, useSafeAreaInsets, View, type ListRenderers } from 'nitro-ui-renderer'
import { memo, useCallback, useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react'
import { Page } from '../page'
import { port, react, useScreen } from '../port'
import { SeriesChart } from '../reader/chart'
import { findMatches, parseChapters, type Section } from '../reader/document'
import { getFind, marksOf, setFind, subscribeFind } from '../reader/find'
import { onJump } from '../reader/jump'
import type { Day } from '../reader/series'
import { LabText, runsOf } from '../reader/text-view'
import type { Routes } from '../routes'
import { Choice } from '../theme/choice'
import { Glass } from '../theme/glass'
import { useTheme } from '../theme/use'

export function Reader() {
  // A lab that failed to open says so, as on every screen.
  return port.failure ? <Page screen="reader" summary={() => ''} /> : <Document />
}

let corpus: { sections: Section[]; days: Day[] } | undefined

/** Read and parsed once a launch; the contents sheet lists the same sections. */
export function readCorpus() {
  corpus ??= {
    sections: parseChapters(Array.from({ length: labStore.chapterCount() }, (_, index) => labStore.chapterText(index))),
    days: labStore.series(),
  }
  return corpus
}

type Rows = { chart: null; section: number }

const Chart = memo(function Chart() {
  const theme = useTheme()
  return (
    <View layout={{ paddingHorizontal: 16, paddingTop: 12 }}>
      <SeriesChart days={readCorpus().days} theme={theme} />
    </View>
  )
})

const SectionRow = memo(function SectionRow({ section, onReveal }: { section: number; onReveal: (section: number, alignment: number) => void }) {
  const theme = useTheme()
  const find = useSyncExternalStore(subscribeFind, getFind)
  const { segments } = readCorpus().sections[section]!
  const runs = useMemo(() => runsOf(segments, theme), [segments, theme])
  const { marks, current, jump } = marksOf(find, section)
  return (
    <View layout={{ paddingHorizontal: 16, paddingVertical: 10 }}>
      <LabText
        runs={runs}
        marks={marks}
        current={current}
        jump={jump}
        markColor={processColor(`${theme.role('status.warn')}40`)}
        currentColor={processColor(`${theme.role('status.warn')}a0`)}
        blockColor={processColor(theme.inset)}
        onReveal={(alignment) => onReveal(section, alignment)}
      />
    </View>
  )
})

function Document() {
  const theme = useTheme()
  const insets = useSafeAreaInsets()
  const navigation = useNavigation<StackNavigationProp<Routes>>()
  const { sections } = readCorpus()
  const find = useSyncExternalStore(subscribeFind, getFind)
  const [anchor, setAnchor] = useState<{ type: 'section'; key: string; alignment: number }>()
  const jumps = useRef(0)

  // The list re-reads an anchor only when it changes, and drops it at a drag: each jump gets an alignment of its own.
  const show = useCallback((section: number) => {
    jumps.current += 1
    setAnchor({ type: 'section', key: String(section), alignment: (jumps.current % 2) * 1e-9 })
  }, [])

  const search = useCallback(
    (query: string) => {
      const matches = findMatches(sections, query)
      setFind({ query, matches, current: 0 })
      if (matches[0]) show(matches[0].section)
    },
    [sections, show],
  )
  const openContents = useCallback(() => navigation.navigate('Contents'), [navigation])
  useScreen('reader', search, { onContents: openContents })
  useEffect(() => onJump(show), [show])

  const step = (by: 1 | -1) => {
    const { matches, current } = getFind()
    if (!matches.length) return
    const next = (current + by + matches.length) % matches.length
    setFind({ ...getFind(), current: next })
    show(matches[next]!.section)
  }

  const [{ source, renderers }] = useState(() => {
    const source = new ListDataSource<Rows>({ isContentEqualByType: { chart: () => true, section: () => true } })
    source.replaceData([
      { type: 'chart', key: 'chart', data: null },
      ...sections.map((_, index) => ({ type: 'section' as const, key: String(index), data: index })),
    ])
    const reveal = (section: number, alignment: number) => {
      if (alignment > 0) setAnchor({ type: 'section', key: String(section), alignment })
    }
    const renderers: ListRenderers<Rows> = {
      chart: () => <Chart />,
      section: ({ item }) => <SectionRow section={item.data} onReveal={reveal} />,
    }
    return { source, renderers }
  })

  return (
    <View layout={{ flex: 1, paddingTop: insets.top }} style={{ background: theme.canvas }}>
      {find.query !== '' && (
        <Glass radius={theme.control / 2 + 6} layout={{ marginHorizontal: 12, marginBottom: 6, padding: 6, flexDirection: 'row', alignItems: 'center', gap: 6 }}>
          <Text numberOfLines={1} color={theme.ink} layout={{ flex: 2, marginLeft: 8 }}>
            {find.matches.length ? `${find.current + 1} of ${find.matches.length}` : 'No matches'}
          </Text>
          <Choice label="Previous" theme={theme} onPress={() => step(-1)} />
          <Choice label="Next" theme={theme} onPress={() => step(1)} />
        </Glass>
      )}
      <List dataSource={source} renderers={renderers} anchorItem={anchor} estimatedItemSize={600} contentPadding={{ bottom: insets.bottom }} layout={{ flex: 1 }} />
    </View>
  )
}
