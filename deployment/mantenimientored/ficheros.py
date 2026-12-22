#!/usr/bin/env python3
"""Lista ruta, SHA-256 y atributos extendidos (tipo de contenido de Storage) de los ficheros de una carpeta."""
import hashlib, os, sys

def fallar(error):
    raise error

raiz = sys.argv[1]
lineas = []
for carpeta, _, nombres in os.walk(raiz, onerror=fallar):
    for nombre in nombres:
        ruta = os.path.join(carpeta, nombre)
        with open(ruta, "rb") as f:
            suma = hashlib.file_digest(f, "sha256").hexdigest()
        atributos = sorted((a, os.getxattr(ruta, a).hex()) for a in os.listxattr(ruta) if a.startswith("user."))
        lineas.append(f"{os.path.relpath(ruta, raiz)!r} {suma} {atributos}")
print("\n".join(sorted(lineas)))
