# Tennis Buddee build entry points (requirement F-2).
# Thin wrapper: each target calls one tool. Targets whose spec has not landed yet
# fail with "not implemented" so `make ci` can never pass by skipping a step.

PY := uv run --frozen python
PYTEST := uv run --frozen pytest

# Ordered by phase: Phase 0 steps first, then firmware (Phase 1).
CI_STEPS := versions-check skeleton-check tools-test fixtures-check deps-check protocol-check \
            core-test py-test swift-test golden shots wasm firmware-build firmware-test

.PHONY: ci $(CI_STEPS) protocol

ci: $(CI_STEPS)

versions-check:
	$(PY) tools/versions_check.py

skeleton-check:
	$(PY) tools/skeleton_check.py

tools-test: py-core
	$(PYTEST) -q

# --- not implemented yet: each is replaced by the task that builds it ---
NOT_YET = @echo "make $@: not implemented (see .kiro/specs/$(1)/tasks.md)" >&2; exit 1

fixtures-check:
	$(PY) tools/fixtures_check.py

deps-check:
	$(PY) tools/deps_check.py

PROTOGEN := PYTHONPATH=protocol/gen $(PY) -m tb_protogen

protocol:
	$(PROTOGEN) generate

protocol-check:
	$(PROTOGEN) check
	$(VECTORS) --check

VECTORS := PYTHONPATH=protocol/gen:protocol/generated/python $(PY) protocol/tests/make_vectors.py

# Regenerate golden vectors after an intended schema change (review the diff before committing).
vectors:
	$(VECTORS)

core-config:
	$(PY) core/tools/gen_config.py

core-test:
	$(PY) core/tools/gen_config.py --check
	cmake -S core -B build/core -DTB_SANITIZE=ON -DCMAKE_BUILD_TYPE=Debug
	cmake --build build/core
	ctest --test-dir build/core --output-on-failure

# Firmware (spec .kiro/specs/firmware). -j 2: the ESP-IDF build is memory-hungry on this machine.
# ESP-IDF itself fails the build if the app image outgrows its partition.
partitions-check:
	$(PY) tools/check_partitions.py

firmware-build: partitions-check
	cd firmware && pio run -e racket -j 2

firmware-test:
	cmake -S firmware/host -B build/firmware-host -DCMAKE_BUILD_TYPE=Debug
	cmake --build build/firmware-host
	ctest --test-dir build/firmware-host --output-on-failure
# --- golden fixture replay (core tasks 12, 13) ---
C_FLAGS := -std=c11 -Wall -Wextra -Wpedantic -Werror -Wshadow -Wdouble-promotion -Wstrict-prototypes \
           -ffp-contract=off -fsanitize=address,undefined -fno-sanitize-recover=all -g
REPLAY_PY := PYTHONPATH=core/bindings/python:protocol/generated/python $(PY) replay/check_golden.py

replay-c:
	mkdir -p build/replay
	cc $(C_FLAGS) -I core/include -I protocol/generated/c/include core/src/*.c \
	   protocol/generated/c/src/tb_proto.c replay/c/replay.c -lm -o build/replay/replay

replay-swift:
	$(SWIFTPM) --product tb-replay

# firmware task 13: shot analysis per fixture (C only for now; Swift/Python/WASM bindings follow with Phase 2)
replay-shots:
	mkdir -p build/replay
	cc $(C_FLAGS) -I core/include -I protocol/generated/c/include core/src/*.c \
	   protocol/generated/c/src/tb_proto.c replay/c/shots.c -lm -o build/replay/shots

shots: replay-shots
	$(PY) replay/check_shots.py

shots-update: replay-shots
	$(PY) replay/check_shots.py --update

golden: py-core replay-c replay-swift
	$(REPLAY_PY) --c build/replay/replay --swift "$$($(SWIFTPM) --show-bin-path)/tb-replay"

# Rewrite fixtures/*.golden.txt after an intended algorithm change; review the diff before committing.
golden-update: py-core
	$(REPLAY_PY) --update

py-core:
	cd core/bindings/python && $(PY) tb_core/_build.py

py-test: py-core
	$(PYTEST) -q core/bindings/python/tests

# Hypothesis property tests (kiro-workflow tasks 9-11; also part of tools-test). HYPOTHESIS_PROFILE=explore hunts longer.
.PHONY: pbt
pbt: py-core
	$(PYTEST) -q core/bindings/python/tests/test_properties.py firmware/host/pbt

# --disable-sandbox: SwiftPM's manifest sandbox cannot start inside an already-sandboxed shell (agent, some CI).
SWIFTPM := swift build --disable-sandbox --build-path build/swift

swift-test:
	$(SWIFTPM)
	swift test --disable-sandbox --build-path build/swift

# Phase 2 app (apple/App). The .xcodeproj is generated from project.yml. The sandbox flags let SwiftPM and the
# Swift macro plugins (@Observable, @Model, #Preview) run inside an already-sandboxed shell (agent, some CI).
APP_SIM ?= iPhone 16
XCODEBUILD := xcodebuild -project apple/App/TennisBuddee.xcodeproj -derivedDataPath build/app -skipMacroValidation \
              -IDEPackageSupportDisableManifestSandbox=YES -IDEPackageSupportDisablePluginExecutionSandbox=YES \
              'OTHER_SWIFT_FLAGS=$$(inherited) -disable-sandbox'
.PHONY: app-project app-build app-test app-uitest app-install agent-tools agent-tools-check

# Coach tool schemas: agent/tools.yaml -> agent/generated/{swift,python} (CO-3).
agent-tools:
	$(PY) agent/gen_tools.py
	$(PY) agent/gen_levels.py
	$(PY) agent/gen_tips.py

agent-tools-check:
	$(PY) agent/gen_tools.py --check
	$(PY) agent/gen_levels.py --check
	$(PY) agent/gen_tips.py --check

# The page a coach reads to sign the tips (CQ-6): runs/tip-review-sheet.md
agent-tip-sheet:
	$(PY) agent/gen_tips.py --sheet

# CO-9: the real coach model on this Mac. MODEL defaults to the pinned file downloaded into build/models/.
MODEL ?= build/models/LFM2.5-1.2B-Instruct-QAD-Q4_0.gguf
.PHONY: agent-eval
agent-eval:
	swift build --disable-sandbox --build-path build/swift -c release --product tb-coach-eval
	mkdir -p runs
	build/swift/release/tb-coach-eval $(MODEL) agent/eval/questions.yaml runs/coach-eval.json

# The drill catalogue the dataset generator reads (agent/dataset/drills.json), from the Swift drill library.
.PHONY: agent-drills agent-colab-bundle
agent-drills:
	swift build --disable-sandbox --build-path build/swift -c release --product tb-coach-eval
	mkdir -p agent/dataset
	build/swift/release/tb-coach-eval --drills agent/dataset/drills.json

# Package train/dev splits + training scripts for Google Colab (never includes test.jsonl).
agent-colab-bundle:
	$(PY) agent/train/make_colab_bundle.py

app-project:
	cd apple/App && xcodegen generate

app-build: app-project
	$(XCODEBUILD) -scheme TennisBuddee -destination 'generic/platform=iOS' -allowProvisioningUpdates build

# Store and coach tests run on the Dev build (no on-device model runtime: llama.cpp has no simulator slice).
app-test: app-project
	$(XCODEBUILD) -scheme TennisBuddeeDev -destination 'platform=iOS Simulator,name=$(APP_SIM)' test

# APP-2: taps every control on every screen with the simulated racket
app-uitest: app-project
	$(XCODEBUILD) -scheme TennisBuddeeUI -destination 'platform=iOS Simulator,name=$(APP_SIM)' test

# Build for and install on a plugged-in iPhone: make app-install DEVICE=<udid from `xcrun devicectl list devices`>
app-install: app-project
	$(XCODEBUILD) -scheme TennisBuddee -destination 'id=$(DEVICE)' -allowProvisioningUpdates build
	xcrun devicectl device install app --device $(DEVICE) build/app/Build/Products/Debug-iphoneos/TennisBuddee.app

# core task 14 (C-1, C-15): core compiled to WebAssembly must replay every fixture bit-identically to the host.
# The same C replay runner is built with emcc and run under Node (NODERAWFS reads the fixture from disk).
WASM_FLAGS := -std=c11 -O2 -ffp-contract=off -Wall -Wextra -Wpedantic -Werror -Wshadow -Wdouble-promotion \
              -Wstrict-prototypes -sNODERAWFS=1 -sEXIT_RUNTIME=1

wasm:
	@command -v emcc >/dev/null || { echo "make wasm: emcc not found. Install it: brew install emscripten" >&2; exit 1; }
	mkdir -p build/wasm
	@# emcc emits CommonJS; the root package.json says "type": "module", so mark this folder CommonJS.
	echo '{"type": "commonjs"}' > build/wasm/package.json
	emcc $(WASM_FLAGS) -I core/include -I protocol/generated/c/include core/src/*.c \
	     protocol/generated/c/src/tb_proto.c replay/c/replay.c -o build/wasm/replay.js
	@for f in fixtures/*.bin; do \
	  node build/wasm/replay.js "$$f" | cmp -s - "$${f%.bin}.golden.txt" \
	    && echo "ok   $$(basename $$f .bin): wasm identical to golden" \
	    || { echo "FAIL $$(basename $$f .bin): wasm differs from golden" >&2; exit 1; }; \
	done
