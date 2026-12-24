// The hello twin's screen (PROTOCOL.md section 1): the tab shell with nothing in it, and the port's signposts.
import { View } from 'react-native';

import type { LabScreen } from '../launch';
import { useScreenSignals } from '../screen-page';

export function HelloScreen({ screen }: { screen: LabScreen }) {
  useScreenSignals(screen);
  return <View testID="hello" className="flex-1 bg-surface-canvas" />;
}
