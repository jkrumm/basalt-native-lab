// P6: who took the photo, under which licence, and where it came from, as a sheet (SH5).
import { Linking } from 'nitro-links'
import { ScrollView, ScrollViewContent, TapGestureRecognizer, Text, useSafeAreaInsets, View } from 'nitro-ui-renderer'
import { useMemo } from 'react'
import { webLink } from '../photos/model'
import { react } from '../port'
import type { Routes } from '../routes'
import { useTheme } from '../theme/use'

function Field({ label, value, address }: { label: string; value: string; address?: string }) {
  const theme = useTheme()
  const link = webLink(address)
  const tap = useMemo(() => {
    if (!link) return []
    const recognizer = new TapGestureRecognizer()
    recognizer.onTap = () =>
      react(() => {
        Linking.openURL(link).catch((error: unknown) => console.error(`lab: open ${link}: ${String(error)}`))
      })
    return [recognizer]
  }, [link])
  return (
    <View gestureRecognizers={tap} layout={{ marginBottom: 16 }}>
      <Text color={theme.muted} fontSize={13}>
        {label}
      </Text>
      <Text color={link ? theme.accent : theme.ink}>{value}</Text>
    </View>
  )
}

export function Info({ route }: { route: { params: Routes['Info'] } }) {
  const theme = useTheme()
  const insets = useSafeAreaInsets()
  const { photo } = route.params
  return (
    <ScrollView contentInsetAdjustmentBehavior="never" layout={{ flex: 1 }} style={{ background: theme.canvas }}>
      <ScrollViewContent layout={{ paddingTop: insets.top + 8, paddingBottom: insets.bottom + 16, paddingHorizontal: 20 }}>
        <Field label="Title" value={photo.title} />
        <Field label="Author" value={photo.author} address={photo.authorUrl} />
        <Field label="Licence" value={photo.licence} address={photo.licence} />
        <Field label="Source" value={photo.landingUrl} address={photo.landingUrl} />
      </ScrollViewContent>
    </ScrollView>
  )
}
