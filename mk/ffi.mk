# The UniFFI surface (nl-core-ffi, core/ffi): one crate, two bridges. Both builds run in the Apple slot, their output is untracked.
.PHONY: ffi-xcframework ffi-swift-test ffi-rn ffi-lint

ffi-xcframework: ## core/ffi/build/LabCore.xcframework (Mac, iPhone, simulator) and the Swift bindings of the package core/ffi/swift
	scripts/apple-slot core/ffi/build-xcframework.sh

ffi-swift-test: ffi-xcframework ## Every method of the surface from Swift
	scripts/apple-slot swift test --package-path core/ffi/swift

ffi-rn: ## The React Native package core/ffi/rn: XCFramework, TypeScript and C++ bindings, turbo module, podspec
	scripts/apple-slot core/ffi/build-rn.sh

check: ffi-swift-test

# The lead gate (toolchain-check, mk/toolchain.mk) lists its scripts by hand: parse ours with it.
toolchain-check: ffi-lint
ffi-lint:
	@for f in core/ffi/*.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -x -S warning core/ffi/*.sh || exit 1; fi
