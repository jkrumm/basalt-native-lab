import { NativeTabs } from 'expo-router/native-tabs';
import { useCSSVariable } from 'uniwind';

import { SCREENS } from '../../launch';
import { SCREEN } from '../../screens';

export default function Tabs() {
  const accent = useCSSVariable('--color-brand-brand-fill');

  return (
    <NativeTabs tintColor={String(accent)}>
      {SCREENS.map((name) => (
        <NativeTabs.Trigger key={name} name={name} testID={`${name}-tab`}>
          <NativeTabs.Trigger.Label>{SCREEN[name].title}</NativeTabs.Trigger.Label>
          <NativeTabs.Trigger.Icon sf={SCREEN[name].symbol} />
        </NativeTabs.Trigger>
      ))}
    </NativeTabs>
  );
}
