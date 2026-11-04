# C/C++ Debugging Reference

## Debugging amd64/Linux Binaries on macOS (Apple Silicon)

When running x86_64 Linux binaries in Docker on Apple Silicon (via Rosetta):

### GDB does NOT work under Rosetta
- `gdb` inside `--platform linux/amd64` containers **cannot access x86 registers** through Rosetta emulation
- Even with `--security-opt seccomp=unconfined --cap-add=SYS_PTRACE`, GDB fails with `Couldn't get registers: Input/output error`
- This is a fundamental Rosetta limitation — it emulates x86 instructions but doesn't expose x86 register state to ptrace

### Use LD_PRELOAD signal handler instead
For catching SEGFAULTs, build a small shared library with a signal handler that calls `backtrace()`:

```c
// seghandler.c
#include <signal.h>
#include <execinfo.h>
#include <stdio.h>
#include <unistd.h>
void segfault_handler(int sig) {
    void *array[50];
    size_t size = backtrace(array, 50);
    fprintf(stderr, "\n*** SEGFAULT (signal %d) ***\n", sig);
    backtrace_symbols_fd(array, size, STDERR_FILENO);
    _exit(139);
}
__attribute__((constructor))
void install_handler(void) { signal(SIGSEGV, segfault_handler); }
```

Compile: `gcc -shared -fPIC -O0 -g -o libseghandler.so seghandler.c`

Run: `LD_PRELOAD=/path/to/libseghandler.so ./program`

### Build flags for useful backtraces
- Use `-O0 -g -rdynamic` in CFLAGS for debug builds
- `-rdynamic` exports all symbols so `backtrace_symbols` can resolve function names
- Use `addr2line -e binary -f -C <addr>` inside the container to resolve addresses to source file:line

### Full workflow
1. Build with `-O0 -g -rdynamic` and include `gdb` + `binutils` in Docker image
2. Run with `LD_PRELOAD=libseghandler.so` to catch crash and get backtrace addresses
3. Use `addr2line` inside the same container to resolve addresses to source locations
4. Fix the bug and rebuild

## Debugging Build Issues

### CI Build Failures
- **Check CI status**: `gh pr checks` or `gh pr checks --watch`
- **View specific failure**: `gh run view <run-id> --log-failed`
- **View all logs**: `gh run view <run-id> --log`

### Common Build Problems

#### Missing Header Files
- **Symptom**: `fatal error: 'header.h' file not found`
- **Solution**: Add missing include directories to `target_include_directories`
- **Example**: `target_include_directories(target PUBLIC $<BUILD_INTERFACE:${CMAKE_SOURCE_DIR}/src/include>)`

#### Math Function Redeclaration
- **Symptom**: `warning: incompatible redeclaration of library function 'logb'`
- **Solution**: Use `check_symbol_exists` instead of `check_function_exists` with proper header inclusion
- **Example**: `set(CMAKE_REQUIRED_LIBRARIES m)` then `check_symbol_exists(logb "math.h" HAVE_LOGB)`

#### Bison Parser Issues
- **Symptom**: Generated parser headers not found or circular dependencies
- **Solution**: Ensure correct include paths and header generation order
- **Key**: Generated headers can be included in `.y` files — this goes into the generated `.c` file

#### Conditional Compilation Errors
- **Symptom**: Code accessing undefined struct members when features disabled
- **Solution**: Wrap feature-specific code in `#ifdef FEATURE_NAME` guards
- **Example**: `#ifdef OSDI` around OSDI-specific code

#### Static Library Linking Order
- **Symptom**: Massive undefined reference errors during linking (`trnoise_state_free`, `cx_*`, `klu_*`, etc.)
- **Root Cause**: Static libraries must be linked in reverse dependency order
- **Solution**: Order libraries from most dependent to least dependent, duplicate if needed for circular deps
- **Pattern**: `target_link_libraries(target PRIVATE ${DEVICE_LIBS} ${CORE_LIBS} ${DEVICE_LIBS})`
- **Reference**: https://eli.thegreenplace.net/2013/07/09/library-order-in-static-linking

### Build Process Tips
1. **Systematic approach**: Fix compilation errors before linking errors
2. **Check all targets**: Ensure fixes apply to executable, shared library, and TCL targets
3. **Cross-platform testing**: Verify fixes work on Linux, macOS, and Windows
4. **Use proper CMake patterns**: Prefer target-based configurations over global settings
