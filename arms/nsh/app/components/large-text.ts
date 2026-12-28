import { fontScale } from "nsh";

/** Above this, a row no longer holds its text side by side or on one line, so layouts stack and wrap. */
export const largeText = () => fontScale() > 1.3;
