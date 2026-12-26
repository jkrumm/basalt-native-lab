import { cleanup, type InputRef } from "nsh";
import { Input } from "nsh/base";
import { findStep, searchField } from "../actions";
import { query, react } from "../store";

/** SH2: the one search text; each screen filters by `query`. */
export function SearchField(props: { class: string }) {
  let field: InputRef | undefined;
  cleanup(() => {
    if (searchField() === field) searchField.set(undefined);
  });
  return (
    <Input
      ref={(ref: InputRef) => {
        field = ref;
        searchField.set(ref);
      }}
      value={query()}
      onChange={({ value }) => react(() => query.set(value))}
      submitBehavior="submit"
      onSubmit={() => findStep()?.(1)}
      placeholder="Search"
      accessibilityLabel="Search"
      autoCapitalize="none"
      autoCorrect={false}
      returnKeyType="search"
      class={`h-(--control-h) rounded-lg bg-surface-field px-3 text-sm text-foreground placeholder:text-muted-foreground ${props.class}`}
    />
  );
}
