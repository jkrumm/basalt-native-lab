import { cleanup, fontScale, type InputRef } from "nsh";
import { Input } from "nsh/base";
import { findStep, searchField, typing } from "../actions";
import { density } from "../theme";
import { HEIGHT } from "../tokens";
import { query, search } from "../store";

/** SH2: the one search text; each screen filters by `query`. */
export function SearchField(props: { class: string }) {
  let field: InputRef | undefined;
  cleanup(() => {
    if (searchField() === field) searchField.set(undefined);
    typing.set(false);
  });
  return (
    <Input
      ref={(ref: InputRef) => {
        field = ref;
        searchField.set(ref);
      }}
      value={query()}
      onChange={({ value }) => search(value)}
      submitBehavior="submit"
      onSubmit={() => findStep()?.(1)}
      placeholder="Search"
      onFocus={() => typing.set(true)}
      onBlur={() => typing.set(false)}
      accessibilityLabel="Search"
      autoCapitalize="none"
      autoCorrect={false}
      returnKeyType="search"
      // A field does not size to its text, so its box grows with the text size.
      style={{ height: HEIGHT[density()] * fontScale() }}
      class={`rounded-lg bg-surface-field px-3 text-sm text-foreground placeholder:text-muted-foreground ${props.class}`}
    />
  );
}
