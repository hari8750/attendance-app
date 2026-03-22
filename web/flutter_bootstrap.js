{{flutter_js}}
{{flutter_build_config}}

const _swVersion = {{flutter_service_worker_version}};

// Force cache-bust for legacy clients that cached main.dart.js as immutable.
if (_flutter && _flutter.buildConfig && _flutter.buildConfig.builds) {
  for (const build of _flutter.buildConfig.builds) {
    if (build && build.mainJsPath) {
      build.mainJsPath =
          build.mainJsPath + '?v=' + encodeURIComponent(String(_swVersion));
    }
  }
}

_flutter.loader.load({
  serviceWorkerSettings: {
    serviceWorkerVersion: _swVersion,
  },
});
