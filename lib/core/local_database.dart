// 本地 SQLite 存储入口。
// 通过条件导入在原生平台使用 dart:io 的实现（sqflite + FFI），在 Web 上
// 回退到 stub（抛出 UnsupportedError）。这样 Web 构建不会编译 sqflite。
export 'local_database_stub.dart' if (dart.library.io) 'local_database_io.dart';
