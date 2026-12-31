#!/usr/bin/env bash
# Runtime test of an installed profile, or a staged pair of CMake files.
set -euo pipefail
umask 077
tools=${1:-"$HOME/.config/setup/toolchains"}
[[ "$tools" = /* && -f "$tools/llvm.cmake" ]] || {
    echo "Expected an absolute toolchain directory containing llvm.cmake" >&2
    exit 2
}
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"
export CCACHE_DIR="$tmp/cache" CLANG_MODULE_CACHE_PATH="$tmp/modules"
cat >main.cpp <<'CPP'
#include <array>
#include <iostream>
#include <numeric>
int main() {
    const std::array<int, 3> terms{1, 2, 3};
    std::cout << std::accumulate(terms.begin(), terms.end(), 0) << '\n';
}
CPP
cat >stack.cpp <<'CPP'
#include <llvm/IR/LLVMContext.h>
#include <llvm/IR/Module.h>
#include <mlir/IR/MLIRContext.h>
int main() {
    llvm::LLVMContext context;
    llvm::Module module("sample", context);
    mlir::MLIRContext dialects;
    return module.empty() ? 0 : 1;
}
CPP
cat >CMakeLists.txt <<'CMAKE'
cmake_minimum_required(VERSION 3.23)
project(NativeCheck LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 20)
if(CHECK_PACKAGES)
  find_package(LLVM CONFIG REQUIRED)
  find_package(MLIR CONFIG REQUIRED)
  add_executable(stack stack.cpp)
  target_include_directories(stack SYSTEM PRIVATE ${MLIR_INCLUDE_DIRS} ${LLVM_INCLUDE_DIRS})
  # Loading both static LLVMCore and the LLVM dylib registers options twice.
  if(LLVM_LINK_LLVM_DYLIB)
    target_link_libraries(stack PRIVATE MLIRIR LLVM)
  else()
    target_link_libraries(stack PRIVATE MLIRIR LLVMCore)
  endif()
endif()
add_executable(sample main.cpp)
CMAKE
check_build() {
    local variant=$1
    cmake -G Ninja -S . -B "$variant" --toolchain "$tools/$variant.cmake" \
        -DCHECK_PACKAGES="$2"
    cmake --build "$variant" --verbose >"$variant.log" 2>&1 || {
        cat "$variant.log" >&2
        return 1
    }
    test "$("./$variant/sample")" = 6
    test -s "$variant/compile_commands.json"
    clangd --compile-commands-dir="$PWD/$variant" --check="$PWD/main.cpp"
    clang-tidy --checks='-*,bugprone-use-after-move' -p "$PWD/$variant" "$PWD/main.cpp"
}
check_build llvm ON
./llvm/stack
grep -Fq -- '--ld-path=' llvm.log
# A server without a compilation database still needs C++ standard headers.
mkdir empty
clangd --compile-commands-dir="$PWD/empty" --check="$PWD/main.cpp"
if [[ $(uname -s) == Darwin ]]; then
    check_build apple OFF
    # Explicitly supplied drivers must not collide with a wrapper default.
    clangd --query-driver=/usr/bin/clang++ --compile-commands-dir="$PWD/apple" --check="$PWD/main.cpp"
fi
printf 'module {}\n' | mlir-opt >/dev/null
lldb-dap --version
llvm-config --version
