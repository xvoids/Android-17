# Проверка альтернатив ASan runtime на macOS ARM64

Проверка 4 декабря 2026 г. использовала собранный для K518 Rust 1.93.1,
`MacBuild/asan-redzone.rs`, SDK Command Line Tools 15.4 и `-Zexternal-clangrt`.
Проверялся нативный arm64-срез каждой библиотеки; исполняемый тест запускался
с тайм-аутом 20 секунд.

- Apple Clang из активного Xcode, resource directory `clang/21`: компоновка
  завершилась ошибкой отсутствующего символа `___asan_version_mismatch_check_v8`.
- AOSP `prebuilts/clang/host/darwin-x86/clang-r584948b`, runtime LLVM 22:
  компоновка прошла, но проверочная программа не завершилась за 20 секунд.

Обе альтернативы не прошли проверку и не заменяют используемый в
`setup-rust-asan` Homebrew LLVM runtime. Этот эксперимент не подтверждает,
что другие выпуски Apple Clang или LLVM несовместимы. Рабочий runtime и
проверка redzone остаются обязательными для полной сборки.
