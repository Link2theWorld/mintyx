#include "file_drop.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/method_result_functions.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <ole2.h>
#include <shellapi.h>

#include <memory>
#include <string>
#include <utility>

#include "utils.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

FORMATETC FilesFormat() {
  return {CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
}

EncodableList PathsIn(IDataObject* data) {
  EncodableList paths;
  FORMATETC format = FilesFormat();
  STGMEDIUM medium = {};
  if (FAILED(data->GetData(&format, &medium))) {
    return paths;
  }
  if (medium.tymed == TYMED_HGLOBAL && medium.hGlobal != nullptr) {
    const HDROP drop = static_cast<HDROP>(medium.hGlobal);
    const UINT count = ::DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
    for (UINT i = 0; i < count; ++i) {
      const UINT length = ::DragQueryFileW(drop, i, nullptr, 0);
      std::wstring path(static_cast<size_t>(length) + 1, L'\0');
      ::DragQueryFileW(drop, i, path.data(), length + 1);
      paths.push_back(EncodableValue(Utf8FromUtf16(path.c_str())));
    }
  }
  ::ReleaseStgMedium(&medium);
  return paths;
}

}  // namespace

class FileDropTarget : public IDropTarget {
 public:
  FileDropTarget(HWND view, flutter::BinaryMessenger* messenger)
      : view_(view),
        channel_(std::make_unique<flutter::MethodChannel<EncodableValue>>(
            messenger, "com.follow.clash/file_drop",
            &flutter::StandardMethodCodec::GetInstance())) {}

  // Another process may hold on to this after the window has gone.
  void Detach() { channel_ = nullptr; }

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid,
                                           void** object) override {
    if (object == nullptr) {
      return E_POINTER;
    }
    if (iid != __uuidof(IUnknown) && iid != __uuidof(IDropTarget)) {
      *object = nullptr;
      return E_NOINTERFACE;
    }
    *object = static_cast<IDropTarget*>(this);
    AddRef();
    return S_OK;
  }

  ULONG STDMETHODCALLTYPE AddRef() override {
    return static_cast<ULONG>(::InterlockedIncrement(&references_));
  }

  ULONG STDMETHODCALLTYPE Release() override {
    const LONG left = ::InterlockedDecrement(&references_);
    if (left == 0) {
      delete this;
    }
    return static_cast<ULONG>(left);
  }

  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* data, DWORD keys,
                                      POINTL point, DWORD* effect) override {
    FORMATETC format = FilesFormat();
    has_files_ = data != nullptr && data->QueryGetData(&format) == S_OK;
    answer_ = std::make_shared<bool>(false);
    return DragOver(keys, point, effect);
  }

  HRESULT STDMETHODCALLTYPE DragOver(DWORD keys, POINTL point,
                                     DWORD* effect) override {
    if (effect == nullptr) {
      return E_INVALIDARG;
    }
    if (channel_ == nullptr || !has_files_) {
      *effect = DROPEFFECT_NONE;
      return S_OK;
    }
    // OLE wants an answer at once, and gets Dart's last one to this drag.
    channel_->InvokeMethod(
        "over", std::make_unique<EncodableValue>(PointIn(point)),
        std::make_unique<flutter::MethodResultFunctions<EncodableValue>>(
            [answer = answer_](const EncodableValue* result) {
              const bool* taken =
                  result == nullptr ? nullptr : std::get_if<bool>(result);
              *answer = taken != nullptr && *taken;
            },
            nullptr, nullptr));
    *effect = *answer_ ? *effect & DROPEFFECT_COPY : DROPEFFECT_NONE;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragLeave() override {
    answer_ = std::make_shared<bool>(false);
    if (channel_ != nullptr && has_files_) {
      channel_->InvokeMethod("leave", nullptr);
    }
    has_files_ = false;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE Drop(IDataObject* data, DWORD keys, POINTL point,
                                 DWORD* effect) override {
    if (effect == nullptr) {
      return E_INVALIDARG;
    }
    const bool taken = channel_ != nullptr && has_files_ && data != nullptr &&
                       *answer_ && (*effect & DROPEFFECT_COPY) != 0;
    // Never a move, after which Explorer would delete the files.
    *effect = taken ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    if (!taken) {
      return DragLeave();
    }
    EncodableMap drop = PointIn(point);
    drop[EncodableValue("paths")] = EncodableValue(PathsIn(data));
    channel_->InvokeMethod("drop",
                           std::make_unique<EncodableValue>(std::move(drop)));
    has_files_ = false;
    answer_ = std::make_shared<bool>(false);
    return S_OK;
  }

 private:
  virtual ~FileDropTarget() = default;

  // In Flutter's logical pixels, from the view's top left.
  EncodableMap PointIn(POINTL screen) const {
    POINT point = {screen.x, screen.y};
    ::ScreenToClient(view_, &point);
    const double scale = ::FlutterDesktopGetDpiForHWND(view_) / 96.0;
    return {{EncodableValue("x"), EncodableValue(point.x / scale)},
            {EncodableValue("y"), EncodableValue(point.y / scale)}};
  }

  HWND view_;
  std::unique_ptr<flutter::MethodChannel<EncodableValue>> channel_;
  LONG references_ = 1;
  bool has_files_ = false;

  // Made anew for each drag, for an answer to an earlier one to miss it.
  std::shared_ptr<bool> answer_ = std::make_shared<bool>(false);
};

// The main thread is in a single-threaded apartment already, to which this
// only adds drag and drop.
FileDrop::FileDrop(HWND view, flutter::BinaryMessenger* messenger)
    : view_(view), ole_initialized_(SUCCEEDED(::OleInitialize(nullptr))) {
  if (!ole_initialized_) {
    return;
  }
  target_ = new FileDropTarget(view_, messenger);
  if (FAILED(::RegisterDragDrop(view_, target_))) {
    target_->Release();
    target_ = nullptr;
  }
}

FileDrop::~FileDrop() {
  if (target_ != nullptr) {
    ::RevokeDragDrop(view_);
    target_->Detach();
    target_->Release();
  }
  if (ole_initialized_) {
    ::OleUninitialize();
  }
}
