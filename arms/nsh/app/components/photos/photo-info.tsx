// P6: who took the photo, under which licence, and where it came from.
import { Text, View } from "nsh";
import { Link } from "nsh/base";
import type { Photo } from "../../photos-store";

/** Web links only: the manifest is data, and a press must not open a file or another app. */
function Value(props: { text: string; href: string }) {
  return (
    <If when={/^https?:\/\//i.test(props.href)} else={<Text class="text-sm text-foreground">{props.text}</Text>}>
      <Link href={props.href} class="self-start hover:opacity-80">
        <Text class="text-sm text-primary underline">{props.text}</Text>
      </Link>
    </If>
  );
}

function Row(props: { label: string; text: string; href: string }) {
  return (
    <View class="gap-0.5">
      <Text class="text-xs text-muted-foreground">{props.label}</Text>
      <Value text={props.text} href={props.href} />
    </View>
  );
}

export function PhotoInfo(props: { photo: Photo | undefined }) {
  return (
    <If
      when={props.photo !== undefined}
      else={<Text class="text-sm text-muted-foreground">No photo selected.</Text>}
    >
      <View testID="photo-info" selectable class="gap-3 pb-4">
        <Row label="Title" text={props.photo?.title ?? ""} href="" />
        <Row label="Author" text={props.photo?.author ?? ""} href={props.photo?.authorUrl ?? ""} />
        <Row label="Licence" text={props.photo?.licence ?? ""} href={props.photo?.licence ?? ""} />
        <Row label="Source" text={props.photo?.landingUrl ?? ""} href={props.photo?.landingUrl ?? ""} />
      </View>
    </If>
  );
}
