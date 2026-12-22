/** The token preview: every role of the BASALT token object as a swatch with its name, and the type scale. */
import { vars } from 'basalt-ui/core/cn'
import { Section } from 'basalt-ui/page'
import { BASALT } from 'basalt-ui/tokens'

const ROLES = Object.entries(BASALT).flatMap(([name, value]) => (typeof value === 'string' ? [{ name, value }] : []))

export function ThemePreview() {
  return (
    <>
      <Section title="Roles">
        <ul className="flex flex-wrap gap-4">
          {ROLES.map(({ name, value }) => (
            <li key={name} className="flex items-center gap-2">
              <span aria-hidden className="size-6 rounded-ctrl bg-(--swatch)" style={vars({ '--swatch': value })} />
              <span className="text-xs">{name}</span>
            </li>
          ))}
        </ul>
      </Section>
      <Section title="Type scale">
        <ul className="flex flex-col gap-2">
          {Object.entries(BASALT.text as Record<string, number>).map(([name, px]) => (
            <li key={name} className="text-(length:--size)" style={vars({ '--size': `${px}px` })}>
              {name}, {px} px
            </li>
          ))}
        </ul>
      </Section>
    </>
  )
}
