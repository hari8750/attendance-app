import 'dart:html';
import 'dart:js_util';
import 'dart:js' as js;

Future<bool> detectFaceWeb(Blob blob) async {
  try {
    final result = await promiseToFuture(
      js.context.callMethod('detectFaceFromBlob', [blob]),
    );
    return result == true;
  } catch (_) {
    return false;
  }
}
