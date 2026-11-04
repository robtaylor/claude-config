# GPU Profiling Guide

## Metal GPU Profiling (macOS / Apple Silicon)

### Quick Validation
Run with Metal API + GPU validation to check for shader errors, buffer overruns, etc:
```bash
MTL_SHADER_VALIDATION=1 METAL_DEVICE_WRAPPER_TYPE=1 ./build/baspacho/tests/MetalLUTest
```

### GPU Kernel Profiling (Recommended)
Log every Metal kernel dispatch with GPU execution time:
```bash
BASPACHO_METAL_PROFILE=1 ./build/baspacho/tests/MetalLUTest \
  --gtest_filter="MetalLU.BlockSparse_float"
```
Output shows kernel name, thread count, and GPU time per dispatch, e.g.:
```
[GPU] lu_getrf_kernel_float                  threads=1   gpu=0.004ms
[GPU] lu_applyRowPerm_kernel_float           threads=1   gpu=0.003ms
[GPU] lu_trsmUpperRight_kernel_float         threads=1   gpu=0.004ms
```
This confirms all operations run on GPU (no CPU fallbacks).

### Programmatic GPU Capture (Recommended for CLI apps)
For CLI (non-GUI) apps, `xctrace` Metal System Trace often shows "No Graphs" for GPU.
Use **programmatic capture** via `MTLCaptureManager` instead — this produces a `.gputrace`
file that opens in Xcode with full GPU debugger (kernel names, buffers, timeline).

BaSpaCho has built-in capture support via `MetalContext::beginCapture()`/`endCapture()`.
The lu_bench tool supports capture via env var:

```bash
# Capture a .gputrace of the FFI benchmark (opens in Xcode GPU debugger)
rm -rf /tmp/baspacho_ffi.gputrace
METAL_CAPTURE_ENABLED=1 BASPACHO_GPU_CAPTURE=/tmp/baspacho_ffi.gputrace \
  ./build/baspacho/benchmarking/lu_bench \
    -d test_data/c6288_sequence -m 5 -S "BaSpaCho_LU_MetalFFI" -v
open /tmp/baspacho_ffi.gputrace   # Opens in Xcode
```

**Requirements**: `METAL_CAPTURE_ENABLED=1` env var must be set before process launch
(enables `MTLCaptureManager` for non-Xcode-launched apps).

### xctrace Metal System Trace with Signposts (Recommended for Timeline Analysis)
For GPU timeline + os_signpost intervals (factor phases, solve, etc.), use `xctrace`
with **both** the "Metal System Trace" template and the "Points of Interest" instrument:
```bash
xctrace record --template "Metal System Trace" \
  --instrument "Points of Interest" \
  --time-limit 10s \
  --output /tmp/metal_trace.trace \
  --launch -- ./build/baspacho/benchmarking/lu_bench \
    -d test_data/c6288_sequence -v -S MetalPipe -R 3
open /tmp/metal_trace.trace
```

**Critical**: The `--instrument "Points of Interest"` flag is required for os_signpost
intervals to appear. Without it, the "Metal System Trace" template alone does NOT
capture signpost data. The output line should confirm:
```
Starting recording with the Metal System Trace template and Points of Interest Instrument.
```

**Tips for short-lived CLI apps**:
- Use `-R N` (outer repetitions) or `--gtest_repeat=N` to generate enough activity
- Use `--time-limit` to auto-stop recording
- Must launch binary directly (not via shell script) or Instruments loses GPU tracking

### xctrace Metal System Trace (Without Signposts)
For driver-level GPU timing only (no signpost intervals):
```bash
xctrace record --template "Metal System Trace" \
  --output /tmp/metal_trace.trace \
  --launch -- ./build/baspacho/tests/MetalLUTest --gtest_repeat=20
open /tmp/metal_trace.trace

# CLI export: count GPU compute dispatches
xctrace export --input /tmp/metal_trace.trace \
  --xpath '/trace-toc/run[@number="1"]/data/table[@schema="metal-application-encoders-list"]' \
  2>&1 | grep -c '<row>'
```

**Note**: Must launch binary directly (not via shell script) or Instruments loses GPU tracking.

### Analysing .trace Files Programmatically (apple-profiler MCP)
The `apple-profiler` MCP plugin can parse `.trace` files directly:
```
profiler_open_trace       — metadata, available tables
profiler_top_functions    — CPU hotspots by cycle weight
profiler_cpu_samples      — full stack traces with timestamps
profiler_hangs            — UI hang detection
profiler_signpost_events  — os_signpost Begin/End/Event entries
profiler_signpost_intervals — matched signpost pairs with durations
profiler_query_table      — generic table query (Metal GPU tables, etc.)
profiler_list_tables      — discover all available table schemas
```

Useful for automated profiling analysis without opening Instruments GUI.
Example: find top CPU functions during a benchmark run:
```
profiler_top_functions(trace_path="/tmp/metal_trace.trace", n=20)
```

### What to Look For
- **Xcode GPU debugger** (`.gputrace`): Shows every compute dispatch with kernel function
  names, buffer bindings, thread group sizes, and execution timeline
- **xctrace encoder list**: Count of GPU dispatches confirms all operations on GPU
- **Driver Processing track** (purple bars in Instruments): Shows command buffer scheduling
  on GPU. Gaps indicate CPU-side stalls or encoder cycling
- **GPU occupancy**: Low occupancy (<10%) suggests the workload is latency-bound.
  Consider moving to CPU or batching across multiple independent workloads

### Common Metal Performance Pitfalls

**Dispatch overhead dominates small ops**: For operations completing in <0.1ms, Metal
dispatch overhead (~0.05ms) is a significant fraction. Move to CPU if the op is
inherently sequential or has few threads.

**MPS (MetalPerformanceShaders) slow for small matrices**: MPS Cholesky/LU decomposition
has high fixed overhead. For n<128, custom GPU kernels or CPU BLAS are faster. For n>256,
CPU BLAS (multi-threaded Accelerate) beats MPS for single-matrix ops.

**Latency-bound SpMV**: Sparse matrix-vector multiply with few nnz/row generates too few
concurrent memory requests per SIMD group. The GPU can't hide SLC latency (~30ns).
If GPU occupancy is <10% and L1 bandwidth is <1% of theoretical, move SpMV to CPU.
CPU with native double is both faster (no dispatch overhead) and more precise.

**External encoder mode gotchas**: `commitPending()`/`waitForGpu()` are no-ops in external
encoder mode. Use encoder cycling (see metal-patterns.md in project memory) to safely
interleave CPU and GPU work.

## CUDA GPU Profiling (NVIDIA / Nsight Systems)

### nsys Profile (No Code Changes Needed)
`nsys` (Nsight Systems CLI) captures all CUDA API calls, kernel launches, cuBLAS/cuSolver calls,
and memory transfers automatically:
```bash
# Full profile with CUDA kernel trace
nsys profile --trace=cuda,nvtx,osrt \
  --output /tmp/cuda_lu_profile \
  ./build/baspacho/tests/CudaLUTest --gtest_filter="CudaLU.BlockSparse_double"

# View summary in terminal
nsys stats /tmp/cuda_lu_profile.nsys-rep

# Open in Nsight Systems GUI
nsys-ui /tmp/cuda_lu_profile.nsys-rep
```

### What to Check in nsys Output
- **CUDA API Summary**: All LU operations should appear as `cusolverDn[D/S]getrf`,
  `cublas[D/S]trsm`, `cublas[D/S]gemm`, and custom CUDA kernels
  (`transposeSquareInPlaceKernel`, `applyRowPermKernel`, `applyRowPermVec[Inv]Kernel`)
- **Memory Transfers**: Only small pivot arrays (n ints per lump) should show as
  `cudaMemcpy` H↔D. No large matrix data transfers.
- **GPU Timeline**: Continuous GPU activity with no CPU compute gaps
- **Kernel Duration**: Shows actual GPU execution time per kernel

### Common CUDA Performance Pitfalls

**Per-element cudaMemcpy is catastrophic**: Each `cudaMemcpy` for a single value takes
~10us due to driver overhead. Reading 25K diagonal elements one-by-one = 250ms.
Always batch into a single bulk copy.

**CPU BLAS fallback for small dense ops**: For 16 small dense lumps, cuSolver/cuBLAS
dispatch overhead (~60ms total) dwarfs actual compute. Copy data D→H (~0.3ms for 1.6MB),
run CPU BLAS, copy H→D (~0.15ms). Dense loop: 60ms → 2ms.

### Quick Check (CI-friendly)
```bash
# Just list CUDA API calls to confirm no CPU fallbacks
nsys profile --trace=cuda --stats=true \
  ./build/baspacho/tests/CudaLUTest --gtest_filter="CudaLU.BlockSparse_double" 2>&1 \
  | grep -E "cublas|cusolver|Kernel|cudaMemcpy"
```
