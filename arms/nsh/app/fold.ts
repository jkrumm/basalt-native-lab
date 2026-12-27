/** Case and accents aside, as the localizedStandardContains of arms/swift compares. */
export const fold = (text: string) => text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
