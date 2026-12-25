import { Scroll, Text } from "nsh";
import { Sheet } from "nsh/base";
import { detail, react } from "../store";

/** SH5: the one sheet of the iPhone, at a medium or a large detent. A screen shows its detail with `detail.set(..)`. */
export function DetailSheet() {
  return (
    <Sheet
      open={detail() !== null}
      onOpenChange={({ open }) => {
        if (!open) react(() => detail.set(null));
      }}
      detents={["medium", "large"]}
      closeOnSwipe
      grabber
      grabberClass="h-1.5 w-9 self-center rounded-full bg-border"
      grabberAccessibilityLabel="Resize"
      accessibilityLabel={detail()?.title}
      popupClass="gap-3 rounded-t-2xl bg-popover pt-2 pb-[env(safe-area-inset-bottom)]"
      backdropClass="bg-black/40"
    >
      <Text role="header" class="px-5 text-lg font-semibold text-popover-foreground">
        {detail()?.title}
      </Text>
      <Scroll class="flex-1 px-5">{detail()?.body()}</Scroll>
    </Sheet>
  );
}
