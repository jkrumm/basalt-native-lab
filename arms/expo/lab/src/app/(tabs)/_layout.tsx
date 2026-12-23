import { NativeTabs } from 'expo-router/native-tabs';

import { SCREENS } from '../../launch';
import { SCREEN } from '../../screens';

export default function Tabs() {
  return (
    <NativeTabs>
      {SCREENS.map((name) => (
        <NativeTabs.Trigger key={name} name={name} testID={`${name}-tab`}>
          <NativeTabs.Trigger.Label>{SCREEN[name].title}</NativeTabs.Trigger.Label>
          <NativeTabs.Trigger.Icon sf={SCREEN[name].symbol} />
        </NativeTabs.Trigger>
      ))}
    </NativeTabs>
  );
}
