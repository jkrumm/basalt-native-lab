// C2: the platform's date control over a card: an NSDatePicker on the Mac, a UIDatePicker on the iPhone (lab-nsh).
import { nativeComponent, platform, Text, View } from "nsh";
import { Button, Dialog, Sheet } from "nsh/base";
import { react } from "../store";
import { closeDue, dueDraft, dueEditing, find, setDue } from "./model";

const DatePicker = nativeComponent<{ value: string }, { change: { value: string } }>("lab.date-picker", {
  props: ["value"],
  events: ["change"],
});

const dismiss = ({ open }: { open: boolean }) => {
  if (!open) react(closeDue);
};

function apply(day: string | undefined): void {
  const id = dueEditing();
  if (id === undefined) return;
  react(closeDue);
  void setDue(id, day);
}

function Choice(props: { id: string; label: string; onPress: () => void }) {
  return (
    <Button
      testID={props.id}
      accessibilityLabel={props.label}
      onPress={props.onPress}
      class="h-9 items-center justify-center rounded-lg bg-muted px-3 active:opacity-70"
    >
      <Text class="text-sm text-foreground">{props.label}</Text>
    </Button>
  );
}

function Body() {
  return (
    <View testID="due-editor" class="items-center gap-3 p-4">
      <Text class="line-clamp-1 text-sm font-semibold text-foreground">{find(dueEditing())?.title}</Text>
      {/* The control reports its own size; the minimum keeps a place for it where none is reported, as headless. */}
      <DatePicker
        testID="due-picker"
        style={platform.desktop ? { minWidth: 139, minHeight: 148 } : { minWidth: 320, minHeight: 320 }}
        value={dueDraft()}
        onChange={({ value }) => react(() => dueDraft.set(value))}
      />
      <View class="flex-row gap-2">
        <If when={!!find(dueEditing())?.due}>
          <Choice id="due-clear" label="Remove Due Date" onPress={() => apply(undefined)} />
        </If>
        <Choice id="due-cancel" label="Cancel" onPress={() => react(closeDue)} />
        <Choice id="due-save" label="Save" onPress={() => apply(dueDraft())} />
      </View>
    </View>
  );
}

export function DueEditor() {
  return platform.desktop ? (
    <Dialog
      open={dueEditing() !== undefined}
      onOpenChange={dismiss}
      accessibilityLabel="Due date"
      animation="none"
      class="w-[360px] self-center my-auto rounded-xl border border-border bg-popover"
      backdropClass="bg-black/30"
    >
      <Body />
    </Dialog>
  ) : (
    <Sheet
      open={dueEditing() !== undefined}
      onOpenChange={dismiss}
      detents={["large"]}
      closeOnSwipe
      grabber
      grabberClass="h-1.5 w-9 self-center rounded-full bg-border"
      grabberAccessibilityLabel="Resize"
      accessibilityLabel="Due date"
      popupClass="rounded-t-2xl bg-popover pt-2 pb-[env(safe-area-inset-bottom)]"
      backdropClass="bg-black/40"
    >
      <Body />
    </Sheet>
  );
}
