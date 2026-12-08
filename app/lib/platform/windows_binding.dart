import 'dart:async';
import 'dart:ui' as ui;

import 'package:avet/platform/windows_host.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Flutter's binding with one change: what the app says to `avet/vpn` (on the phone, to the Android side) is answered
/// by [WindowsHost] here, in Dart. The app's shared code stays as it is.
class WindowsBinding extends WidgetsFlutterBinding {
  WindowsBinding._(this._host);

  final WindowsHost _host;

  static WindowsBinding? _made;

  static WindowsBinding ensure(WindowsHost host) =>
      _made ??= WindowsBinding._(host);

  @override
  BinaryMessenger createBinaryMessenger() =>
      HostMessenger(super.createBinaryMessenger(), _host);
}

class HostMessenger implements BinaryMessenger {
  HostMessenger(this._inner, this._host);

  final BinaryMessenger _inner;
  final WindowsHost _host;

  static const channel = 'avet/vpn';
  static const _codec = StandardMethodCodec();

  @override
  Future<ByteData?>? send(String name, ByteData? message) {
    if (name != channel) return _inner.send(name, message);
    return _answer(message);
  }

  Future<ByteData?> _answer(ByteData? message) async {
    final call = _codec.decodeMethodCall(message);
    try {
      return _codec.encodeSuccessEnvelope(
        await _host.handle(call.method, call.arguments),
      );
    } catch (e) {
      return _codec.encodeErrorEnvelope(code: 'host', message: '$e');
    }
  }

  @override
  Future<void> handlePlatformMessage(
    String name,
    ByteData? data,
    ui.PlatformMessageResponseCallback? callback,
  ) async {
    ui.channelBuffers.push(name, data, callback ?? (_) {});
  }

  @override
  void setMessageHandler(String name, MessageHandler? handler) =>
      _inner.setMessageHandler(name, handler);
}
