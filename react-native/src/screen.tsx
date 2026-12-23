import * as React from 'react'
import { Linking, Modal, Pressable, ScrollView, StyleSheet, Switch, Text, View, useColorScheme } from 'react-native'
import { FlowConsent } from './instance'
import type { ConsentDecision, ConsentScreenContent } from './types'

/**
 * Ready-made consent screen. « Accept all » and « Reject all » are the same
 * button, at the same level; nothing is ticked in advance.
 */
export function FlowConsentScreen(props: {
  content: ConsentScreenContent
  onDone?: (decision: ConsentDecision) => void
}): React.JSX.Element {
  const { content, onDone } = props
  const [granted, setGranted] = React.useState<Record<string, boolean>>({})
  const [customizing, setCustomizing] = React.useState(false)
  const [saving, setSaving] = React.useState(false)
  const dark = useColorScheme() === 'dark'
  const ink = { color: dark ? '#fff' : '#111' }

  const save = async (choice: Record<string, boolean>) => {
    if (saving) return
    setSaving(true)
    try {
      onDone?.(
        await FlowConsent.setConsent({
          analytics: choice.analytics === true,
          marketing: choice.marketing === true,
          preferences: choice.preferences === true,
        }),
      )
    } finally {
      setSaving(false)
    }
  }
  const button = (label: string, onPress: () => void, primary: boolean) => (
    <Pressable
      key={label}
      accessibilityRole="button"
      disabled={saving}
      onPress={onPress}
      style={[styles.button, primary ? { backgroundColor: dark ? '#fff' : '#111' } : { borderWidth: 1, borderColor: dark ? '#fff' : '#111' }]}
    >
      <Text style={[styles.label, { color: primary === dark ? '#111' : '#fff' }]}>{label}</Text>
    </Pressable>
  )
  const url = content.privacyPolicyUrl

  return (
    <ScrollView contentContainerStyle={styles.body} style={{ backgroundColor: dark ? '#111' : '#fff' }}>
      <Text accessibilityRole="header" style={[styles.title, ink]}>{content.title}</Text>
      <Text style={ink}>{content.description}</Text>
      {url ? (
        <Text accessibilityRole="link" onPress={() => void Linking.openURL(url)} style={[styles.link, ink]}>
          {content.privacyPolicy}
        </Text>
      ) : null}
      {customizing ? (
        <View>
          <View style={styles.row}>
            <Text style={[styles.rowLabel, ink]}>{content.necessary}</Text>
            <Switch value disabled accessibilityLabel={content.necessary} />
          </View>
          {content.categories.map(({ id, label }) => (
            <View key={id} style={styles.row}>
              <Text style={[styles.rowLabel, ink]}>{label}</Text>
              <Switch
                accessibilityLabel={label}
                value={granted[id] === true}
                onValueChange={(on) => setGranted((all) => ({ ...all, [id]: on }))}
              />
            </View>
          ))}
        </View>
      ) : null}
      {button(content.acceptAll, () => void save(Object.fromEntries(content.categories.map((c) => [c.id, true]))), true)}
      {button(content.rejectAll, () => void save({}), true)}
      {button(customizing ? content.save : content.customize, () => (customizing ? void save(granted) : setCustomizing(true)), false)}
    </ScrollView>
  )
}

/**
 * Shows the consent screen at launch, only where the law requires it. Call
 * `FlowConsent.configure()` before rendering it. Pressing « back » is not a choice.
 */
export function FlowConsentGate(props: {
  debugCountry?: string
  onDone?: (decision: ConsentDecision) => void
}): React.JSX.Element | null {
  const { debugCountry, onDone } = props
  const [content, setContent] = React.useState<ConsentScreenContent | null>(null)
  React.useEffect(() => {
    let active = true
    void (async () => {
      // Server unreachable: ask anyway, with the built-in texts.
      const remote = await FlowConsent.fetchRemoteConfig({ debugCountry }).catch(() => null)
      if (!(await FlowConsent.shouldShowConsentScreen())) return
      const screen = remote?.screen ?? (await FlowConsent.screenContent())
      if (active) setContent(screen)
    })()
    return () => {
      active = false
    }
  }, [debugCountry])
  if (!content) return null
  return (
    <Modal animationType="slide" transparent onRequestClose={() => {}}>
      <View style={styles.backdrop}>
        <View style={styles.sheet}>
          <FlowConsentScreen
            content={content}
            onDone={(decision) => {
              setContent(null)
              onDone?.(decision)
            }}
          />
        </View>
      </View>
    </Modal>
  )
}

const styles = StyleSheet.create({
  backdrop: { flex: 1, justifyContent: 'flex-end', backgroundColor: 'rgba(0,0,0,0.55)' },
  sheet: { maxHeight: '90%', borderTopLeftRadius: 20, borderTopRightRadius: 20, overflow: 'hidden' },
  body: { padding: 24, paddingBottom: 40, gap: 12 },
  title: { fontSize: 22, fontWeight: '600' },
  link: { textDecorationLine: 'underline', paddingVertical: 8 },
  row: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', minHeight: 48 },
  rowLabel: { flex: 1, paddingRight: 12 },
  button: { minHeight: 48, borderRadius: 10, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 16 },
  label: { fontSize: 16, fontWeight: '600' },
})
