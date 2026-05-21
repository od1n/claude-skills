---
name: repair-truncated-files
description: >
  Detectar y reparar archivos web (JS, HTML, CSS, Python) que fueron cortados
  silenciosamente por el Edit o Write tool. Síntomas: SyntaxError "Unexpected end of input",
  archivo termina en medio de una línea, bytes nulos al final, función o tag sin cerrar.
  Usar esta skill cuando: node --check falla con "unexpected end", un archivo JS produce
  errores de sintaxis en la línea final, un HTML le faltan los tags de cierre, se detectan
  bytes nulos (\x00) en un archivo de texto, un archivo tiene menos líneas de las esperadas,
  el servidor API arranca pero una página del portal no carga o lanza ReferenceError en consola.
---

# Reparar archivos truncados silenciosamente

El `Edit` y el `Write` tool pueden truncar archivos sin reportar error, especialmente
cuando el path contiene espacios o el archivo es grande. El resultado es un archivo
que parece guardado pero está cortado a mitad de una expresión, con bytes nulos al
final, o que simplemente pierde las últimas N líneas.

## Diagnóstico rápido

### 1. Verificar todos los JS de un directorio
```bash
python3 << 'PYEOF'
import subprocess, glob

base = '/ruta/al/proyecto/wwwroot/js'
files = sorted(glob.glob(base + '/**/*.js', recursive=True))

ok, fail = [], []
for path in files:
    r = subprocess.run(['node', '--check', path], capture_output=True, text=True)
    name = path.replace(base + '/', '')
    if r.returncode == 0:
        ok.append(name)
    else:
        fail.append((name, r.stderr.strip()[:120]))

print(f'OK: {len(ok)}, Errores: {len(fail)}')
for n, e in fail:
    print(f'  ❌ {n}: {e}')
PYEOF
```

### 2. Detectar bytes nulos (causa común en Windows)
```bash
python3 << 'PYEOF'
import glob

for path in glob.glob('/ruta/**/*.js', recursive=True) + glob.glob('/ruta/**/*.html', recursive=True):
    with open(path, 'rb') as f:
        content = f.read()
    if b'\x00' in content:
        print(f'NULL BYTES ({content.count(b"\\x00")}): {path}')
PYEOF
```

### 3. Ver los últimos bytes del archivo
```bash
python3 << 'PYEOF'
with open('/ruta/al/archivo.js', 'rb') as f:
    c = f.read()
print(f'Bytes: {len(c)}, Líneas: {c.count(b"\\n")}')
print('Últimos 400 bytes:')
print(repr(c[-400:]))
PYEOF
```

---

## Reparación caso A: bytes nulos al final

El archivo es sintácticamente correcto pero tiene `\x00\x00\x00...` al final.
`node --check` reporta "Invalid or unexpected token" en la línea siguiente al código real.

```bash
python3 << 'PYEOF'
path = '/ruta/al/archivo.js'
with open(path, 'rb') as f:
    content = f.read()

clean = content.rstrip(b'\x00')
print(f'Antes: {len(content)} bytes, después: {len(clean)} bytes, nulos eliminados: {len(content)-len(clean)}')

with open(path, 'wb') as f:
    f.write(clean)
PYEOF
```

---

## Reparación caso B: código cortado en medio de una función/bloque

El archivo termina a mitad de un template literal, un `try/catch`, o una función.

**Estrategia:**
1. Leer el archivo y encontrar el punto de corte usando `rfind` de un marcador conocido
2. Recortar hasta el último punto limpio
3. Agregar el código faltante

```bash
python3 << 'PYEOF'
path = '/ruta/al/archivo.js'
with open(path, 'rb') as f:
    content = f.read().decode('utf-8')

# Encontrar hasta dónde el archivo está correcto
# (buscar la última función/bloque completo antes del corte)
cut_marker = '\nfunction nombreDeLaUltimaFuncionCompleta('
idx = content.rfind(cut_marker)
print(f'Corte encontrado en índice: {idx}')
base = content[:idx]

# Agregar el código faltante (reconstruir desde el contexto)
missing = """
function nombreDeLaUltimaFuncionCompleta() {
    // ... código reconstruido
}

// Arranque
init();
"""

final = base + missing
with open(path, 'w', encoding='utf-8') as f:
    f.write(final)

print(f'Escrito. Líneas: {final.count(chr(10))}')
PYEOF
```

---

## Reparación caso C: HTML cortado antes del cierre

El archivo HTML termina en medio de un tag o modal. Node no lo valida, pero el browser
muestra la página rota o el JS falla al buscar elementos por ID.

```bash
python3 << 'PYEOF'
html_path = '/ruta/al/archivo.html'
with open(html_path, 'rb') as f:
    content = f.read().decode('utf-8')

# Localizar el último tag abierto correctamente
cut_marker = '  <div class="modal-body">'  # ajustar al caso
idx = content.rfind(cut_marker)
base = content[:idx]

# Agregar el cierre correcto
closing = """  <div class="modal-body">
    <input type="text" id="searchInput" placeholder="Buscar…" autocomplete="off">
    <div id="searchResults"></div>
  </div>
  </div>
</div>

<script src="/js/app.js"></script>
<script src="/js/pages/mi-pagina.js"></script>
</body>
</html>
"""

final = base + closing
with open(html_path, 'w', encoding='utf-8') as f:
    f.write(final)

print(f'HTML corregido. Líneas: {final.count(chr(10))}')
PYEOF
```

---

## Cómo reconstruir el código faltante

Cuando el código faltante no está en ningún backup, reconstruirlo requiere:

1. **Leer el archivo hasta donde está íntegro** — identificar qué función/bloque quedó a medias
2. **Buscar referencias en otros archivos** — los IDs de elementos DOM referenciados en el JS
   revelan qué estructura HTML falta; las llamadas a funciones revelan qué funciones faltan:
   ```bash
   grep -n "abrirModal\|cerrarModal\|escHtml\|init()" archivo.js
   # Si aparecen llamadas pero no definiciones → esas funciones están en la parte truncada
   ```
3. **Inspeccionar el HTML** para encontrar qué IDs usa el JS y confirmar qué elementos
   debe haber en la parte faltante del HTML
4. **Reconstruir con el contexto** — el patrón de la función es predecible desde las variables
   globales declaradas al inicio del archivo

### Patrón común: archivo JS con init al final
La mayoría de los archivos de página tienen esta estructura:
```js
// variables globales
let datos = [];

// funciones de utilidad
function esc(str) { ... }

// funciones de carga/render
async function cargar() { ... }

// event listeners
document.getElementById('btn').addEventListener('click', ...);

// modal helpers (si aplica)
function abrirModal(id) { ... }
function cerrarModal() { ... }

// arranque
if (!Auth.requireAuth()) throw new Error('No autenticado');
(async () => { await Promise.all([cargarDatos(), cargarCategorias()]); })();
```

Si el archivo termina antes del arranque, agregar las funciones faltantes y la llamada de init.

---

## Verificación post-reparación

```bash
# JS
node --check /ruta/al/archivo.js && echo "✅ Sintaxis OK"

# Ver si hay bytes nulos residuales
python3 -c "
c = open('/ruta/al/archivo.js','rb').read()
print('NULL BYTES:', c.count(b'\\x00'))
print('Últimas 3 líneas:')
print(c.decode('utf-8').strip().split('\\n')[-3:])
"

# Conteo de braces en JS/C# (útil para detectar bloques sin cerrar)
F="/ruta/al/archivo.js"
echo "Opens:  $(tr -cd '{' < "$F" | wc -c)"
echo "Closes: $(tr -cd '}' < "$F" | wc -c)"
```

---

## Prevención futura

Ver la skill `bash-write-large-files` para estrategias de prevención.
En resumen: usar `python3 + write_text()` o heredoc bash para archivos grandes
en paths con espacios, y siempre verificar con `node --check` tras editar.
