# The UniFFI surface (nl-core-ffi, core/ffi): one crate, two bridges. The Mac and iPhone build signs nothing and boots nothing: an ordinary slot, not the Apple one (scripts/apple-slot --build).
# Output is untracked.
.PHONY: ffi-xcframework ffi-swift-test ffi-rn ffi-lint

# FFI_KEEP=1 keeps an XCFramework built from the same content: the three gates that need it each run in a make of their own.

ffi-xcframework: ## core/ffi/build/LabCore.xcframework (Mac, iPhone, simulator) and the Swift bindings of the package core/ffi/swift
	@out=core/ffi/build; key="$$(scripts/changed.sh --key ffi 2>/dev/null)"; \
	if [ -n "$$FFI_KEEP" ] && [ -n "$$key" ] && [ -d $$out/LabCore.xcframework ] && [ -f core/ffi/swift/Sources/LabCore/LabCore.swift ] && [ "$$(cat $$out/.content 2>/dev/null)" = "$$key$${FFI_TARGETS:+ $$FFI_TARGETS}" ]; then \
	  echo "ffi-xcframework: kept, built from this content"; exit 0; \
	fi; \
	scripts/target-seed.sh clone core; \
	scripts/apple-slot --build core/ffi/build-xcframework.sh

ffi-swift-test: ffi-xcframework ## Every method of the surface from Swift
	scripts/apple-slot --build swift test --package-path core/ffi/swift

ffi-rn: ## The React Native package core/ffi/rn: XCFramework, TypeScript and C++ bindings, turbo module, podspec
	@scripts/target-seed.sh clone core
	scripts/apple-slot --build core/ffi/build-rn.sh

.PHONY: gate-ffi
gate-ffi:
	@FFI_KEEP=1 scripts/changed.sh ffi -- $(MAKE) --no-print-directory ffi-swift-test
check check-branch: gate-ffi

# The lead gate (toolchain-check, mk/toolchain.mk) lists its scripts by hand: parse ours with it.
toolchain-check: ffi-lint
ffi-lint:
	@for f in core/ffi/*.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -x -S warning core/ffi/*.sh || exit 1; fi
