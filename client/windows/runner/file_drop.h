#ifndef RUNNER_FILE_DROP_H_
#define RUNNER_FILE_DROP_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

class FileDropTarget;

// Tells Dart about files dragged over |view|, and must go before it does.
class FileDrop {
 public:
  FileDrop(HWND view, flutter::BinaryMessenger* messenger);
  ~FileDrop();

  FileDrop(const FileDrop&) = delete;
  FileDrop& operator=(const FileDrop&) = delete;

 private:
  HWND view_;
  bool ole_initialized_;
  FileDropTarget* target_ = nullptr;
};

#endif  // RUNNER_FILE_DROP_H_
