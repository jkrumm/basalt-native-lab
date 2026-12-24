// The Theme screen: the settings float over the preview.
import { ScrollView, View } from 'react-native';
import { useUniwind } from 'uniwind';

import { HelloScreen } from '../../../lab/hello';
import { HELLO } from '../../../port';
import { useScreenSignals } from '../../../screen-page';
import { Controls } from '../../../theme/controls';
import { GlassPanel } from '../../../theme/glass';
import { Preview } from '../../../theme/preview';
import type { ThemeName } from '../../../theme/tokens';
import { useSettings } from '../../../theme/use-settings';

export default function ThemeRoute() {
  return HELLO ? <HelloScreen screen="theme" /> : <Theme />;
}

function Theme() {
  const settings = useSettings();
  const { theme } = useUniwind();
  useScreenSignals('theme');

  return (
    <ScrollView
      testID="theme-content"
      contentInsetAdjustmentBehavior="automatic"
      className="flex-1 bg-surface-canvas"
      stickyHeaderIndices={[0]}
    >
      <View className="px-3 py-2">
        <GlassPanel solid={settings.glass === 'solid'}>
          <Controls settings={settings} theme={theme as ThemeName} />
        </GlassPanel>
      </View>
      <Preview />
    </ScrollView>
  );
}
