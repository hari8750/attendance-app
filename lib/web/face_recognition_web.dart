import 'dart:html';
import 'dart:js_util';
import 'dart:js' as js;

Future<List<double>?> getEmbedding(Blob blob) async {
  final result = await promiseToFuture(
    js.context.callMethod('getFaceEmbedding', [blob]),
  );

  if (result == null) return null;

  return (result as List).map((e) => e as double).toList();
}

Future<bool> compareFaces(List<double> e1, List<double> e2) async {
  final result = await promiseToFuture(
    js.context.callMethod('compareFaces', [e1, e2]),
  );

  return result == true;
}
