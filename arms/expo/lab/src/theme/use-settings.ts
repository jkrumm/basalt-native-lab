import { useSyncExternalStore } from 'react';

import { getSettings, subscribe } from './settings';

export const useSettings = () => useSyncExternalStore(subscribe, getSettings);
