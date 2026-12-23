"""Windows COM IFileOperation Recycle Bin integration."""

from __future__ import annotations

import ctypes
import uuid
from pathlib import Path
from typing import Any

from hygiene_lib._runtime import engine

_IID_UNKNOWN = "00000000-0000-0000-c000-000000000046"
_IID_PROGRESS_SINK = "04b0f1a7-9490-44bc-96e1-4296a31252e2"
_IID_FILE_OPERATION = "947aab5f-0a5c-4c13-b4d6-4bf7836fc9f8"
_CLSID_FILE_OPERATION = "3ad05575-8857-4850-9277-11b85bdb8e09"
_IID_SHELL_ITEM = "43826d1e-e718-42ee-bc55-a1e261c37bfe"
_S_OK = 0
_E_NOINTERFACE = ctypes.c_int32(0x80004002).value
_E_ABORT = ctypes.c_int32(0x80004004).value
_COINIT_APARTMENTTHREADED = 0x2
_CLSCTX_INPROC_SERVER = 0x1
_OPFLAG_SILENT = 0x0004
_OPFLAG_NOCONFIRMATION = 0x0010
_OPFLAG_ALLOWUNDO = 0x0040
_OPFLAG_NOERRORUI = 0x0400
_OPFLAG_RECYCLEONDELETE = 0x00080000
_OPFLAG_EARLYFAILURE = 0x00100000
_RECYCLE_OPERATION_FLAGS = (
    _OPFLAG_SILENT
    | _OPFLAG_NOCONFIRMATION
    | _OPFLAG_NOERRORUI
    | _OPFLAG_EARLYFAILURE
    | _OPFLAG_ALLOWUNDO
    | _OPFLAG_RECYCLEONDELETE
)
_TSF_DELETE_RECYCLE_IF_POSSIBLE = 0x80
_COM_RELEASE = 2
_FILE_OPERATION_SET_OPERATION_FLAGS = 5
_FILE_OPERATION_DELETE_ITEM = 18
_FILE_OPERATION_PERFORM_OPERATIONS = 21
_FILE_OPERATION_GET_ANY_OPERATIONS_ABORTED = 22
_POINTER_BYTES_64BIT = 8
_GUID_BYTE_LENGTH = 16


class _RecycleBinInfo(ctypes.Structure):
    """SHQUERYRBINFO, at its 64-bit layout."""

    _fields_ = [
        ("cbSize", ctypes.c_uint32),
        ("i64Size", ctypes.c_int64),
        ("i64NumItems", ctypes.c_int64),
    ]


def _hresult_text(status: int) -> str:
    return f"hresult {status & 0xFFFFFFFF:#010x}"


def _guid(text: str) -> Any:
    """A GUID in memory order, to pass where a REFIID or REFCLSID goes."""
    rt_ctypes = engine.ctypes
    return (rt_ctypes.c_ubyte * _GUID_BYTE_LENGTH).from_buffer_copy(
        uuid.UUID(text).bytes_le
    )


def _com_call(instance: int, slot: int, argtypes: tuple[Any, ...], *values: Any) -> int:
    """Call vtable ``slot`` of the COM object at ``instance``; returns its HRESULT."""
    rt_ctypes = engine.ctypes
    vtable = rt_ctypes.cast(
        instance, rt_ctypes.POINTER(rt_ctypes.POINTER(rt_ctypes.c_void_p))
    )[0]
    method = rt_ctypes.WINFUNCTYPE(rt_ctypes.c_int32, rt_ctypes.c_void_p, *argtypes)(
        vtable[slot]
    )
    return method(instance, *values)


class _RecycleProgressSink:
    """An IFileOperationProgressSink that vetoes each delete the shell cannot recycle."""

    def __init__(self, seen: dict[str, bool]) -> None:
        rt_ctypes = engine.ctypes
        hr, u32, ptr = rt_ctypes.c_int32, rt_ctypes.c_uint32, rt_ctypes.c_void_p
        accepted = {
            uuid.UUID(_IID_UNKNOWN).bytes_le,
            uuid.UUID(_IID_PROGRESS_SINK).bytes_le,
        }

        def query_interface(this: int, riid: int, out: Any) -> int:
            if rt_ctypes.string_at(riid, _GUID_BYTE_LENGTH) in accepted:
                out[0] = this
                return _S_OK
            out[0] = None
            return _E_NOINTERFACE

        def reference_count(_this: int) -> int:
            return 1

        def pre_delete(_this: int, flags: int, _item: int) -> int:
            if flags & _TSF_DELETE_RECYCLE_IF_POSSIBLE:
                return _S_OK
            seen["refused"] = True
            return _E_ABORT

        def post_delete(
            _this: int, _flags: int, _item: int, result: int, in_bin: int | None
        ) -> int:
            if result >= 0:
                seen["deleted"] = True
                seen["permanent"] = seen["permanent"] or not in_bin
            return _S_OK

        def proceed(_this: int, *_arguments: Any) -> int:
            return _S_OK

        slots = (
            (hr, (ptr, rt_ctypes.POINTER(ptr)), query_interface),
            (u32, (), reference_count),
            (u32, (), reference_count),
            (hr, (), proceed),
            (hr, (hr,), proceed),
            (hr, (u32, ptr, ptr), proceed),
            (hr, (u32, ptr, ptr, hr, ptr), proceed),
            (hr, (u32, ptr, ptr, ptr), proceed),
            (hr, (u32, ptr, ptr, ptr, hr, ptr), proceed),
            (hr, (u32, ptr, ptr, ptr), proceed),
            (hr, (u32, ptr, ptr, ptr, hr, ptr), proceed),
            (hr, (u32, ptr), pre_delete),
            (hr, (u32, ptr, hr, ptr), post_delete),
            (hr, (u32, ptr, ptr), proceed),
            (hr, (u32, ptr, ptr, ptr, u32, hr, ptr), proceed),
            (hr, (u32, u32), proceed),
            (hr, (), proceed),
            (hr, (), proceed),
            (hr, (), proceed),
        )
        self._callbacks = [
            rt_ctypes.WINFUNCTYPE(restype, ptr, *argtypes)(function)
            for restype, argtypes, function in slots
        ]
        self._vtable = (ptr * len(self._callbacks))(
            *(rt_ctypes.cast(callback, ptr).value for callback in self._callbacks)
        )
        self._object = ptr(rt_ctypes.addressof(self._vtable))
        self.address = rt_ctypes.addressof(self._object)


def recycle_bin_refusal(path: Path) -> str | None:
    """None when the shell reports a Recycle Bin on the path's volume, else why not."""
    rt_ctypes = engine.ctypes
    if rt_ctypes.sizeof(rt_ctypes.c_void_p) != _POINTER_BYTES_64BIT:
        return "recycle-bin-needs-64-bit-python"
    root = path.anchor
    if not root:
        return "no-recycle-bin: no volume root"
    try:
        query = rt_ctypes.WinDLL("shell32").SHQueryRecycleBinW
    except (AttributeError, OSError) as exc:
        return f"no-recycle-bin: shell unavailable: {exc}"
    query.argtypes = [rt_ctypes.c_wchar_p, rt_ctypes.POINTER(_RecycleBinInfo)]
    query.restype = rt_ctypes.c_int32
    info = _RecycleBinInfo(cbSize=rt_ctypes.sizeof(_RecycleBinInfo))
    status = query(root, rt_ctypes.byref(info))
    if status < 0:
        return f"no-recycle-bin: {root} ({_hresult_text(status)})"
    return None


def _path_lexists(path: Path) -> bool:
    try:
        path.lstat()
    except OSError:
        return False
    return True


def _format_recycle_result(
    seen: dict[str, bool],
    outcome: str,
    detail: str = "",
    status: int | None = None,
) -> dict[str, Any]:
    if status is not None:
        detail = f"{detail}: {_hresult_text(status)}"
    return {"outcome": outcome, "detail": detail, "permanent": seen["permanent"]}


def _interpret_recycle_outcome(
    path: Path,
    seen: dict[str, bool],
    status: int,
    aborted_status: int,
    aborted_value: int,
) -> dict[str, Any]:
    if seen["refused"]:
        partial = "; part of it is in the Recycle Bin" if seen["deleted"] else ""
        return _format_recycle_result(
            seen, "refused", f"would-delete-permanently{partial}"
        )
    if _path_lexists(path):
        if status < 0 or aborted_status < 0 or aborted_value:
            return _format_recycle_result(seen, "failed", "recycle-failed", status)
        return _format_recycle_result(seen, "failed", "recycle-unconfirmed")
    if not seen["deleted"]:
        seen["permanent"] = True
    return _format_recycle_result(seen, "removed" if seen["permanent"] else "recycled")


def _execute_recycle_com_operation(
    path: Path,
    rt_ctypes: Any,
    create: Any,
    create_item: Any,
    seen: dict[str, bool],
) -> dict[str, Any]:
    ptr = rt_ctypes.c_void_p
    operation, item = ptr(), ptr()
    try:
        sink = _RecycleProgressSink(seen)
        status = create(
            _guid(_CLSID_FILE_OPERATION),
            None,
            _CLSCTX_INPROC_SERVER,
            _guid(_IID_FILE_OPERATION),
            rt_ctypes.byref(operation),
        )
        if status < 0:
            return _format_recycle_result(
                seen, "refused", "file-operation-unavailable", status
            )
        status = _com_call(
            operation.value,
            _FILE_OPERATION_SET_OPERATION_FLAGS,
            (rt_ctypes.c_uint32,),
            _RECYCLE_OPERATION_FLAGS,
        )
        if status < 0:
            return _format_recycle_result(
                seen, "refused", "recycle-flags-refused", status
            )
        status = create_item(
            str(path), None, _guid(_IID_SHELL_ITEM), rt_ctypes.byref(item)
        )
        if status < 0:
            return _format_recycle_result(
                seen, "failed", "shell-item-unavailable", status
            )
        status = _com_call(
            operation.value,
            _FILE_OPERATION_DELETE_ITEM,
            (ptr, ptr),
            item.value,
            sink.address,
        )
        if status < 0:
            return _format_recycle_result(seen, "failed", "recycle-not-queued", status)
        status = _com_call(operation.value, _FILE_OPERATION_PERFORM_OPERATIONS, ())
        aborted = rt_ctypes.c_int32()
        aborted_status = _com_call(
            operation.value,
            _FILE_OPERATION_GET_ANY_OPERATIONS_ABORTED,
            (ptr,),
            rt_ctypes.byref(aborted),
        )
        return _interpret_recycle_outcome(
            path, seen, status, aborted_status, aborted.value
        )
    finally:
        for instance in (item, operation):
            if instance.value:
                _com_call(instance.value, _COM_RELEASE, ())


def windows_recycle(path: Path) -> dict[str, Any]:
    """Send one path to the Recycle Bin through IFileOperation, never deleting it."""
    rt_ctypes = engine.ctypes
    seen = {"refused": False, "deleted": False, "permanent": False}
    if rt_ctypes.sizeof(rt_ctypes.c_void_p) != _POINTER_BYTES_64BIT:
        return _format_recycle_result(
            seen, "refused", "recycle-bin-needs-64-bit-python"
        )
    ptr = rt_ctypes.c_void_p
    try:
        ole32, shell32 = rt_ctypes.WinDLL("ole32"), rt_ctypes.WinDLL("shell32")
        initialize, create = ole32.CoInitializeEx, ole32.CoCreateInstance
        uninitialize = ole32.CoUninitialize
        create_item = shell32.SHCreateItemFromParsingName
    except (AttributeError, OSError) as exc:
        return _format_recycle_result(seen, "refused", f"shell-unavailable: {exc}")
    initialize.argtypes = [ptr, rt_ctypes.c_uint32]
    initialize.restype = rt_ctypes.c_int32
    create.argtypes = [ptr, ptr, rt_ctypes.c_uint32, ptr, rt_ctypes.POINTER(ptr)]
    create.restype = rt_ctypes.c_int32
    uninitialize.argtypes = []
    uninitialize.restype = None
    create_item.argtypes = [rt_ctypes.c_wchar_p, ptr, ptr, rt_ctypes.POINTER(ptr)]
    create_item.restype = rt_ctypes.c_int32
    status = initialize(None, _COINIT_APARTMENTTHREADED)
    if status < 0:
        return _format_recycle_result(
            seen, "refused", "no-single-threaded-apartment", status
        )
    try:
        return _execute_recycle_com_operation(
            path, rt_ctypes, create, create_item, seen
        )
    finally:
        uninitialize()
