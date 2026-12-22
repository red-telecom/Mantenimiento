{{flutter_js}}
{{flutter_build_config}}

// Los símbolos que no tiene la letra de la aplicación (emojis) se sirven desde aquí: no se pide nada a Google.
_flutter.loader.load({
  serviceWorkerSettings: { serviceWorkerVersion: {{flutter_service_worker_version}} },
  config: { fontFallbackBaseUrl: "/fuentes/" },
});
