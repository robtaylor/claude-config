# Global Learnings

Cross-project patterns and discoveries that apply across codebases.

## Build Systems & Package Management

### Torch Binary vs Source Build Tradeoff (2026-03-02)
**Insight**: Building Torch from source requires extensive patching (CMake CUDA fixes, XPU ops, pthread library issues) and 30+ minutes per build. Pre-compiled binaries are significantly more reliable and faster. Source builds are only justified if exact configuration control is needed; for most use cases, binary distributions are preferable.

**Context**: When evaluating whether to support source builds in a project, consider: (1) compilation time cost, (2) patching burden, (3) user customization requirements. If <5% of users need source builds, dropping support reduces maintenance 10-20×. Can always add back for specific versions if demand emerges.

### Nix Flake Lock Synchronization for Reproducibility (2026-03-02)
**Insight**: Nix flakes with many version-pinned inputs (CUDA toolkit, Torch binary, XPU dependencies) are sensitive to drift. When any input updates, flake.lock must be regenerated. CI failures often trace to stale lock files. Enforce `nix flake update` in dependency bump commits; don't commit updated versions without lock files.

**Context**: In multi-dependency build systems managed via Nix, always: (1) Update version in flake.nix, (2) Run `nix flake update`, (3) Commit both files together, (4) Test full build in CI. Forgetting step 2 causes "works locally, fails in CI" problems where lock file has old version.

### CMake CUDA Toolkit Discovery Failures (2026-03-02)
**Insight**: CMake's `find_package(CUDA)` fails silently on Apple Silicon when mixing native and Rosetta architectures, or when CUDA toolkit is in non-standard paths (e.g., conda environments). Error messages are cryptic ("CUDA compiler not found") when the real issue is CMAKE_CUDA_COMPILER pointing to wrong architecture. Explicit toolkit path specification and architecture checks prevent these failures.

**Context**: When supporting multi-platform builds (especially Apple Silicon), always explicitly set `CMAKE_CUDA_COMPILER` and validate its architecture matches the target. Use `file` command to verify: `file $(which nvcc)` should show "Mach-O 64-bit executable arm64" on Apple Silicon native, not "x86_64". Add explicit checks in CMakeLists.txt.

### GitHub Actions Version Management & Node.js Compatibility (2026-03-02)
**Insight**: GitHub Actions runners upgraded to Node 24 in early 2026. Actions using Node 16 or 18 (e.g., `actions/setup-python@v3`) fail with "node not found" errors. Community-maintained actions (setup-python@v4+, setup-node@v4+, checkout@v4+) updated faster than official examples. Pin to latest action versions, not specific Node versions.

**Context**: When CI fails after runner image updates, check: (1) GitHub runner release notes for Node version bump, (2) Action versions in your workflow, (3) Run `gh workflow view` to see action versions. Update all actions to latest v4+ versions. Don't hard-pin to specific major versions; let marketplace maintain compatibility.

### Compute Capability Generation from CUDA Queries (2026-03-02)
**Insight**: Different CUDA versions support different GPU compute capabilities (CC). CUDA 11.8 dropped CC 3.5, CUDA 12.0 dropped CC 5.0, etc. Hardcoding capabilities breaks on unexpected hardware. Solution: Query CUDA installation (`nvcc --query-gpu-arch`) to discover native CC, then generate `-gencode arch=compute_XX,code=sm_XX` for each supported CC range. Fallback to conservative defaults if query fails.

**Context**: When packaging CUDA kernels, avoid hardcoding compute capabilities. Use CUDA's own discovery tools. If binary needs to support multiple generations, generate code for all CCs in supported range (e.g., CC 6.0-9.0 for modern NVIDIA). This prevents "kernel not supported on this GPU" errors after GPU upgrades.

## Infrastructure & CI

### Archive Migration: Communicating Deprecation Clearly (2026-03-02)
**Insight**: Moving a project to a new repo (e.g., kernel-builder → kernels/builder) requires clear signaling. Update README first with migration notice and flake.nix redirect instructions. Mark old repo as archived in GitHub settings. Some users will miss the notice; expect 6+ months of "where did kernel-builder go?" issues. Provide a clear deprecation period with working pointers.

**Context**: When sunsetting a project, update documentation within 24 hours of major change announcement. Provide: (1) Link to new location, (2) Migration instructions (updated flake.nix entries), (3) Compatibility note (old flakes still work but unmaintained). Leave old repo accessible for 6-12 months before archiving.

### Self-Hosted GPU Runner Setup on macOS (2026-03-02)
**Insight**: GitHub Actions self-hosted runners with GPU on macOS can be set up with 90% automation, leaving only GitHub token registration manual (1 minute, cannot be automated). Key steps: (1) download runner binary (2.321.0 for stable support), (2) isolated Python venv with PyTorch, (3) LaunchAgent service template, (4) manual token registration via GitHub web UI. Environment setup (download, venv, service templates) can be completely scripted; only token registration requires human interaction.

**Context**: When building CI infrastructure for GPU-accelerated ML on macOS, automate all non-auth steps to minimize friction. Pre-test MPS/Metal availability before asking users to register runner—saves time troubleshooting environment setup later. Use conditional workflow labels (e.g., `[self-hosted, metal]`) to avoid noise and allow selective testing.

## Development Tools & Process

### AI Agent Attribution in Version Control (2026-03-05)
**Insight**: Proper attribution of AI-assisted development requires specific commit message structure: a `Co-developed-by: Claude Code v$version ($model)` tag (mandatory for transparency), NOT a `Signed-off-by` tag (which is a legal certification only humans can make). Promotional language like "Generated with [Claude Code]" should be omitted—keep commit messages technical. Version lookup requires shell invocation (`~/.claude/local/claude --version`) before committing.

**Context**: When committing AI-assisted code changes, include the Co-developed-by tag for proper attribution. This maintains transparency in git history and distinguishes AI assistance from human legal certification. Omit promotional tags to keep commits professional and focused on technical changes.

### Permission Hook Architecture for Complex Bash Validation (2026-03-05)
**Insight**: Validating permission-sensitive Bash commands (pipes, command substitution, redirects) requires multi-stage parsing: tokenize by pipes and redirects, classify each stage (command, redirect-dest, substitution context), then apply stage-specific rules. Quoted strings prevent parsing of metacharacters inside them. Pattern: build a decision tree for each command stage, validate each independently, then combine results. Handles cases like `echo "$(cmd1) | $(cmd2)" | cmd3` correctly.

**Context**: When building permission/security hooks for shell execution, avoid regex-only approaches—they fail on complex nested structures. Instead: (1) tokenize commands into logical stages, (2) track context (quoted, substitution depth), (3) validate each stage against rules, (4) reject if any stage violates policy. This scales better than monolithic regex and produces clearer error messages.

## CUDA & GPU Compilation

### XLA FFI Stream Parameter Unwrapping (2026-03-10)
**Insight**: XLA FFI passes `PlatformStream` (opaque platform-specific wrapper) to custom FFI handlers, not raw `cudaStream_t`. Attempting to cast or use the wrapper directly in CUDA kernel launches causes segmentation faults. Solution: XLA provides `GetNativeStream()` API to extract the underlying `cudaStream_t` from the platform wrapper before using it in kernel calls. Different platforms (CUDA, TPU, HIP) return different types from GetNativeStream().

**Context**: When implementing GPU kernels in XLA FFI handlers, always extract the native stream: `cudaStream_t stream = GetNativeStream(gpu_stream);` before passing to `cudaMemcpy()`, kernel launches, or other CUDA APIs. Never pass the platform wrapper directly to CUDA functions.

### Header Inclusion Order: CUDA before XLA FFI (2026-03-10)
**Insight**: CUDA headers and XLA FFI headers have conflicting forward declarations. If `cuda_runtime_api.h` is included after XLA headers, compilation fails with "PlatformStream not in scope" or similar errors. Root cause: XLA FFI headers provide platform-specific type aliases that conflict with CUDA's definitions. Correct order: (1) system CUDA headers first, (2) local project headers, (3) XLA FFI headers last.

**Context**: In C++ files that bridge CUDA kernels and XLA FFI, maintain strict inclusion order:
```cpp
#include <cuda_runtime_api.h>  // CUDA first
#include "my_ffi_handler.h"    // Local headers
#include "xla/ffi/api.h"       // XLA FFI last
```
Violating this order causes subtle compilation failures that only appear when combining CUDA and FFI in the same translation unit.

### CMake FetchContent Scope and Cross-File References (2026-03-10)
**Insight**: Libraries downloaded via `FetchContent_Declare()` + `FetchContent_MakeAvailable()` exist only within the CMakeLists.txt scope where they're declared. Variables like `Eigen3_SOURCE_DIR` become unavailable in files that include that CMakeLists.txt. To share downloaded targets across multiple CMake files, use `get_target_property()` to extract library paths and include directories into parent-scope variables before returning.

**Context**: When using FetchContent for multi-file builds (e.g., separate kernels.cu and handler.cpp):
```cmake
# In src/CMakeLists.txt:
FetchContent_MakeAvailable(Eigen)
get_target_property(EIGEN_INCLUDE_DIR Eigen3::Eigen INTERFACE_INCLUDE_DIRECTORIES)
set(EIGEN_INCLUDE_DIR "${EIGEN_INCLUDE_DIR}" PARENT_SCOPE)

# Then in parent CMakeLists.txt:
target_include_directories(my_target PRIVATE ${EIGEN_INCLUDE_DIR})
```
Without PARENT_SCOPE exports, dependent targets cannot find the downloaded libraries.

### BLAS Library Detection Gaps in Linux (2026-03-10)
**Insight**: CMake's `find_package(BLAS)` succeeds but often returns empty `BLAS_LIBRARIES` on Linux when OpenBLAS is available but not in standard system paths (e.g., conda environments, Nix derivations). This causes silent linker failures when BLAS symbols are needed by cuDSS or other libraries. Workaround: explicitly link against `openblas` target or use `pkg-config` to find OpenBLAS include/lib paths.

**Context**: When packaging GPU libraries that depend on BLAS, avoid relying solely on CMake's BLAS discovery. Instead: (1) Try `find_package(BLAS)`, (2) If empty or missing, explicitly check for openblas: `find_library(OPENBLAS_LIB NAMES openblas)`, (3) If still missing, document as required dependency. This prevents "undefined reference to dgemm_" at link time.

### Position-Independent Code for Static Libraries in Shared Objects (2026-03-10)
**Insight**: Static libraries (e.g., Eigen, cuDSS) compiled without `-fPIC` (POSITION_INDEPENDENT_CODE) cannot be linked into shared Python extensions (.so files). The linker will succeed, but the extension fails at load time with "relocation R_X86_64_PC32" errors. FetchContent targets must explicitly set `POSITION_INDEPENDENT_CODE ON` before compilation. This is non-obvious because static libraries usually don't require PIC, but they do when they'll be absorbed into a shared object.

**Context**: When using FetchContent for libraries that will be linked into a .so extension:
```cmake
set(CMAKE_POSITION_INDEPENDENT_CODE ON)  # For all targets in this scope
FetchContent_MakeAvailable(MyStaticLib)
```
Or configure the external project to inherit the PIC setting. Without this, CI passes but users get runtime load failures on wheels.

## GPU Simulation & Timing

### GPU Double-Buffer Stage Synchronization in Kernel Pipelines (2026-02-28)
**Insight**: Multi-stage GPU kernels with double-buffering (input stage, compute stage, output stage) require careful synchronization when reading back computed values. If you read a value at the wrong stage, you get stale data from the previous iteration. This manifests as timing metadata lag or incorrect arrival times.

**Context**: When implementing GPU kernels with pipelined execution and double-buffering, ensure read operations happen at the correct stage. Metal kernels and CUDA threadblocks may have different synchronization semantics; test both code paths independently.

### SDF Timing Extraction: Post-PnR Always Trumps Pre-PnR (2026-02-28)
**Insight**: SDF timing files from post-place-and-route (post-PnR) are canonical and supersede pre-PnR timing. Pre-PnR timing is estimated, post-PnR reflects actual routed delays (parasitic RC extraction, interconnect). When both versions exist, discard pre-PnR to avoid timing confusion.

**Context**: Multi-stage physical design flows (synthesis → place-and-route → sign-off) produce multiple timing snapshots. Always prefer the latest, most-refined timing (post-PnR/post-sign-off) for accuracy. Implement explicit version preference in timing extraction pipelines.

### P&R Tool Robustness: Fallback Strategy for Sign-Off Crashes (2026-02-28)
**Insight**: Commercial P&R tools (e.g., librelane) can crash during sign-off checks (IR drop, antenna, DRC) despite successful routing. Instead of treating crash as fatal, fall back to the intermediate routed netlist which often contains most routing information with a subset of sign-off checks skipped.

**Context**: When integrating P&R into CI pipelines, implement graceful degradation: catch P&R crashes, check for intermediate outputs, and use best-available result. This enables progress even when final sign-off hangs. Document which optimizations/checks were skipped in the fallback path.

## Build Systems & Infrastructure

### ccache Integration in Makefiles (2026-02-28)
**Insight**: ABC's incremental build system can be significantly accelerated by enabling `ccache` in the Makefile. Adding conditional ccache wrapper (check for existence, fallback gracefully) speeds up rebuild cycles by 3-5x without breaking clean builds.

**Context**: Large C/C++ projects with Makefiles benefit from transparent ccache integration. Unlike CMake, Makefile-based builds need explicit ccache configuration via CC/CXX variables.

## Logic Synthesis & Optimization

### AIG Round-Trip Origin Loss via Aig_Man_t (2026-02-28)
**Insight**: Converting GIA (Gia_Man_t) → AIG (Aig_Man_t) → GIA loses per-object metadata because Aig_Man_t structure has no origin field. Cannot recover via direct reverse mapping; must anchor on invariant CO driver mappings and propagate backward through fanin cones.

**Context**: When implementing metadata (origins, attributes, source locations) across graph representations with different structure definitions, identify invariant anchor points (combinational outputs, primary inputs) that survive conversion losslessly. Then use those anchors to seed backward propagation for missing data.

### Structural Hashing Changes Object Identities (2026-02-28)
**Insight**: ABC's `&read` command (without `-s` flag) enables structural hashing by default, which renumbers all AIG objects to create a canonical representation. Cannot map objects via direct index correspondence; must use the vNodes vector mapping returned by the reader.

**Context**: When reading AIGs with potential structural optimization, always retrieve and use the identity mapping vector rather than assuming object IDs remain stable. This applies to any graph-based optimizer that implements deduplication.

### Per-AND Origin Tracking in Synthesis Maps (2026-02-28)
**Insight**: Synthesis tool map files (.sym) record \src attributes per AND object, NOT per primary input. Bottom-up origin propagation from inputs yields incomplete coverage; top-down propagation from combinational outputs through fanin cones achieves 100%.

**Context**: When backtracking from synthesis output to source code, trace backward from observable outputs rather than forward from inputs. Output-driven propagation captures all optimization artifacts (merged gates, partial logic), while input-driven propagation misses internal nodes.

### IF Mapper Origin Propagation via iCopy (2026-02-28)
**Insight**: ABC's IF mapper (Gia_ManIf) duplicates GIA structure during mapping; origins must be propagated via If_Obj_t::iCopy field which tracks the original object each mapped gate came from. Failure to propagate during If_ObjNew() calls loses origin ancestry.

**Context**: When implementing mappers that duplicate graph structure, ensure every new object carries a reference to its source, then use that reference to seed origin/attribute propagation in post-mapping fusion.

## APIs & Libraries

### XAIGER "y" Extension Variable-Length Encoding (2026-02-28)
**Insight**: The XAIGER "y" extension packs per-object origins into variable-length arrays (similar to ULEB128) achieving ~30% space savings vs. storing uint32 per object. Offset tracking during write/read must account for variable sizes—cannot index into the array with object IDs directly.

**Context**: When extending binary graph formats, variable-length encoding saves substantial space for sparse metadata but requires careful offset calculation during serialization. Pre-compute cumulative offsets or use an offset index to avoid O(n) lookups during deserialization.

## Debugging Techniques

### CO Driver Mapping for Round-Trip Recovery (2026-02-28)
**Insight**: After GIA round-trips (GIA→AIG→GIA), combinational outputs (COs) maintain 1:1 mapping between old and new GIA. Use CO drivers as anchor points to seed origin recovery, then propagate backward through fanin cones. This recovers ~90% of missing origins that were lost during AIG conversion.

**Context**: When metadata is lost during intermediate transformations with no direct reverse mapping available, identify structural invariants (outputs, dedicated pins) that survive conversion, and use them as anchors for backward propagation of derived metadata.

### Rehashing Invalidates Direct Object Pointers (2026-02-28)
**Insight**: Gia_ManRehash can reallocate the Gia_Obj_t array, invalidating any stored pointers to objects. After rehashing, must refresh vNodes mappings and re-index any per-object arrays. This is a common source of subtle memory corruption bugs.

**Context**: In graph-based data structures where structure array reallocation occurs during optimization, always use object IDs (handles) rather than stored pointers. If pointers are unavoidable, refresh them after any operation that might reallocate the array.

## GPU Sparse Solvers

### Metal Deferred GPU Synchronization for Operation Batching (2026-02-28)
**Insight**: Metal command queues guarantee sequential execution but have high per-submission overhead (~1-2ms per buffer on M-series). Instead of immediately submitting command buffers after each GPU operation (potrf, trsm, GEMM), defer submission until necessary (before readback or dependent CPU work). Batch sequential operations into single buffers: e.g., potrf→trsm into one buffer, GEMM→assemble into another. This reduces command queue pressure and saves ~25% latency on single factorization workflows.

**Context**: When optimizing GPU solvers on Metal (especially for small problems where kernel execution time is <5ms), profiling often shows command submission overhead dominates actual compute. Use `commitPending()`/`waitForGpu()` pattern: accumulate operations without committing, then flush when necessary. Key gotcha: must explicitly `flush()` or `waitForGpu()` before reading GPU data back via `get()`, otherwise you read stale values from before submission.
