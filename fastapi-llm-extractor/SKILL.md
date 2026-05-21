---
name: fastapi-llm-extractor
description: >
  Crear un servicio Python FastAPI que extrae datos estructurados de imágenes o documentos
  usando múltiples backends de LLM (Ollama local, Groq, Anthropic). Incluye: endpoint de
  salud con estado del modelo, endpoint de extracción con imagen base64, configuración
  por .env, integración con consumidor C#, y prompt engineering para OCR confiable.
  Usar esta skill cuando: el usuario quiere digitalizar facturas, recibos, formularios
  o documentos con IA, necesita un servicio OCR con IA que funcione offline (Ollama)
  o en la nube (Anthropic/Groq), quiere un microservicio Python que consuma LLMs y sea
  llamado desde C# o cualquier API, necesita multi-backend con fallback, o quiere extraer
  JSON estructurado de una imagen con un LLM vision.
---

# FastAPI — Servicio de extracción LLM con múltiples backends

Este patrón implementa un microservicio Python que acepta imágenes y devuelve
datos estructurados usando LLMs con capacidad visual (vision). Soporta tres backends:
Ollama (local, sin costo), Groq (nube, gratis tier), y Anthropic (nube, alta calidad).

---

## Estructura del proyecto

```
digitalizador/
  main.py            ← FastAPI app, endpoints /estado y /extraer
  extractor.py       ← lógica de extracción, prompts, backends
  db_writer.py       ← escritura opcional a BD SQLite (si el servicio persiste)
  requirements.txt
  .env               ← API keys (NO subir a git)
  .env.example       ← plantilla sin valores reales (SÍ subir a git)
  run.bat            ← arranque en Windows
```

---

## requirements.txt

```
fastapi
uvicorn
python-dotenv
requests
anthropic
groq
```

---

## .env.example

```
OLLAMA_URL=http://localhost:11434
OLLAMA_MODEL=gemma3:12b
GROQ_API_KEY=
ANTHROPIC_API_KEY=
VISION_BACKEND=ollama   # ollama | groq | anthropic
```

---

## extractor.py — lógica multi-backend

```python
import os, base64, requests, json
from dotenv import load_dotenv

load_dotenv()

VISION_BACKEND  = os.getenv("VISION_BACKEND", "ollama")
OLLAMA_URL      = os.getenv("OLLAMA_URL", "http://localhost:11434")
OLLAMA_MODEL    = os.getenv("OLLAMA_MODEL", "gemma3:12b")
GROQ_API_KEY    = os.getenv("GROQ_API_KEY", "")
ANTHROPIC_API_KEY = os.getenv("ANTHROPIC_API_KEY", "")

# Prompt para extracción de facturas/recibos.
# El campo "encontrado" es clave: le pide al modelo que indique
# explícitamente si la imagen contiene el tipo de documento esperado,
# en lugar de inventar datos cuando la imagen es otra cosa.
PROMPT_FACTURA = """Analiza esta imagen. Si contiene una factura o recibo de compra, extrae los datos.
Responde ÚNICAMENTE con JSON válido (sin markdown, sin ```json), con esta estructura exacta:

{
  "encontrado": true,
  "fecha": "YYYY-MM-DD o DD/MM/YYYY como aparece",
  "numero_factura": "número o código del documento",
  "proveedor": "nombre del vendedor/emisor",
  "rif_proveedor": "RIF o NIT si aparece",
  "items": [
    {"descripcion": "...", "cantidad": 1.0, "precio_unitario": 0.00, "subtotal": 0.00}
  ],
  "subtotal": 0.00,
  "impuesto": 0.00,
  "total": 0.00,
  "moneda": "USD o VES o la moneda del documento",
  "notas": "cualquier dato relevante adicional"
}

Si la imagen NO contiene una factura o recibo (es otra cosa), responde:
{"encontrado": false}

No inventes datos. Si un campo no aparece en la imagen, usa null."""


def modelo_disponible() -> bool:
    """Verificar si el backend actual puede responder."""
    try:
        if VISION_BACKEND == "ollama":
            # Solo verificar que el servicio está activo; no comparar nombre de modelo
            # porque el formato del modelo en /api/tags puede diferir del env var
            r = requests.get(f"{OLLAMA_URL}/api/tags", timeout=5)
            return r.status_code == 200
        elif VISION_BACKEND == "groq":
            return bool(GROQ_API_KEY)
        elif VISION_BACKEND == "anthropic":
            return bool(ANTHROPIC_API_KEY)
    except Exception:
        return False
    return False


def extraer_datos(imagen_bytes: bytes, mime_type: str = "image/jpeg") -> dict:
    """
    Enviar imagen al backend configurado y devolver dict con los datos extraídos.
    Lanza ValueError si el backend no está disponible.
    Lanza RuntimeError si el modelo devuelve JSON inválido.
    """
    if VISION_BACKEND == "ollama":
        return _extraer_ollama(imagen_bytes)
    elif VISION_BACKEND == "groq":
        return _extraer_groq(imagen_bytes, mime_type)
    elif VISION_BACKEND == "anthropic":
        return _extraer_anthropic(imagen_bytes, mime_type)
    else:
        raise ValueError(f"Backend no reconocido: {VISION_BACKEND}")


def _parse_json_respuesta(texto: str) -> dict:
    """
    Limpiar y parsear la respuesta del modelo.
    Los modelos a veces devuelven el JSON envuelto en ```json ... ``` o con texto extra.
    """
    texto = texto.strip()
    # Quitar fences de markdown si los hay
    if texto.startswith("```"):
        lines = texto.split("\n")
        texto = "\n".join(lines[1:-1] if lines[-1].strip() == "```" else lines[1:])
    # Encontrar el primer { y el último }
    inicio = texto.find("{")
    fin    = texto.rfind("}") + 1
    if inicio == -1 or fin == 0:
        raise RuntimeError(f"La respuesta no contiene JSON: {texto[:200]}")
    return json.loads(texto[inicio:fin])


def _extraer_ollama(imagen_bytes: bytes) -> dict:
    b64 = base64.b64encode(imagen_bytes).decode()
    payload = {
        "model": OLLAMA_MODEL,
        "prompt": PROMPT_FACTURA,
        "images": [b64],
        "stream": False,
        "format": "json"   # algunos modelos Ollama respetan esto
    }
    r = requests.post(f"{OLLAMA_URL}/api/generate", json=payload, timeout=120)
    r.raise_for_status()
    texto = r.json().get("response", "")
    return _parse_json_respuesta(texto)


def _extraer_groq(imagen_bytes: bytes, mime_type: str) -> dict:
    from groq import Groq
    b64 = base64.b64encode(imagen_bytes).decode()
    client = Groq(api_key=GROQ_API_KEY)
    resp = client.chat.completions.create(
        model="meta-llama/llama-4-scout-17b-16e-instruct",
        messages=[{
            "role": "user",
            "content": [
                {"type": "text", "text": PROMPT_FACTURA},
                {"type": "image_url",
                 "image_url": {"url": f"data:{mime_type};base64,{b64}"}}
            ]
        }],
        temperature=0.1,
        max_tokens=1024
    )
    texto = resp.choices[0].message.content or ""
    return _parse_json_respuesta(texto)


def _extraer_anthropic(imagen_bytes: bytes, mime_type: str) -> dict:
    import anthropic
    b64 = base64.b64encode(imagen_bytes).decode()
    client = anthropic.Anthropic(api_key=ANTHROPIC_API_KEY)
    msg = client.messages.create(
        model="claude-opus-4-5",
        max_tokens=1024,
        messages=[{
            "role": "user",
            "content": [
                {"type": "image",
                 "source": {"type": "base64", "media_type": mime_type, "data": b64}},
                {"type": "text", "text": PROMPT_FACTURA}
            ]
        }]
    )
    texto = msg.content[0].text if msg.content else ""
    return _parse_json_respuesta(texto)
```

---

## main.py — API FastAPI

```python
from fastapi import FastAPI, UploadFile, File, HTTPException
from fastapi.middleware.cors import CORSMiddleware
import extractor, os

app = FastAPI(title="Digitalizador", version="1.0")

# CORS: permitir solo el origen de la API C# (ajustar puerto)
# No usar allow_origins=["*"] en producción — expone el servicio a cualquier cliente
app.add_middleware(
    CORSMiddleware,
    allow_origins=["https://localhost:5443"],   # origen de la API C# consumidora
    allow_methods=["GET", "POST"],
    allow_headers=["*"],
)

# Secreto compartido con la API C# para auth interna
# Generar al arranque: secrets.token_hex(32)
INTERNAL_TOKEN = os.getenv("INTERNAL_TOKEN", "")

def verificar_token(request):
    """Middleware manual para rutas de escritura."""
    if INTERNAL_TOKEN and request.headers.get("X-Internal-Token") != INTERNAL_TOKEN:
        raise HTTPException(status_code=401, detail="Token interno inválido")


@app.get("/api/estado")
def estado():
    """
    Estado del servicio.
    - ok: True si el backend puede responder (modelo listo)
    - online: siempre True si este endpoint responde
    La API C# consumidora debe separar estos dos campos:
      digitalizadorOnline = HTTP 200 en /api/estado
      modeloListo = ok == True en la respuesta
    """
    return {
        "ok":      extractor.modelo_disponible(),
        "backend": extractor.VISION_BACKEND,
        "modelo":  extractor.OLLAMA_MODEL if extractor.VISION_BACKEND == "ollama" else "",
        "version": "1.0"
    }


@app.post("/api/extraer")
async def extraer(file: UploadFile = File(...)):
    """Extraer datos estructurados de una imagen."""
    if not file.content_type or not file.content_type.startswith("image/"):
        raise HTTPException(status_code=400, detail="El archivo debe ser una imagen")

    contenido = await file.read()
    if len(contenido) > 10 * 1024 * 1024:   # 10 MB máximo
        raise HTTPException(status_code=413, detail="Imagen demasiado grande (máx 10 MB)")

    try:
        datos = extractor.extraer_datos(contenido, file.content_type)
        return {"ok": True, "datos": datos}
    except ValueError as e:
        raise HTTPException(status_code=503, detail=str(e))
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Error de extracción: {e}")


@app.post("/api/backend")
async def cambiar_backend(request):
    """Cambiar el backend LLM en caliente (solo llamar desde la API C# con token interno)."""
    verificar_token(request)
    body = await request.json()
    nuevo = body.get("backend", "")
    if nuevo not in ("ollama", "groq", "anthropic"):
        raise HTTPException(status_code=400, detail="Backend inválido")
    extractor.VISION_BACKEND = nuevo
    return {"ok": True, "backend": nuevo}


if __name__ == "__main__":
    import uvicorn
    # Bind a 127.0.0.1 (no 0.0.0.0) para que solo la API C# en el mismo host pueda acceder
    uvicorn.run("main:app", host="127.0.0.1", port=8080, reload=False)
```

---

## Integración desde C# (consumidor)

```csharp
// En EgresosEndpoints.cs o similar
// Verificar estado del digitalizador
var digitalizadorOnline = false;
var modeloListo = false;

try {
    using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(5) };
    var r = await http.GetAsync("http://localhost:8080/api/estado");
    digitalizadorOnline = r.IsSuccessStatusCode;

    if (digitalizadorOnline) {
        using var doc = await JsonDocument.ParseAsync(await r.Content.ReadAsStreamAsync());
        modeloListo = doc.RootElement.TryGetProperty("ok", out var ok) && ok.GetBoolean();
    }
} catch { /* servicio no disponible */ }

// Extraer datos de una imagen
// (la imagen llega al endpoint C# como multipart/form-data, se reenvía al Python)
async Task<JsonElement> ExtraerConDigitalizador(IFormFile imagen) {
    using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(120) };
    using var form = new MultipartFormDataContent();
    using var stream = imagen.OpenReadStream();
    form.Add(new StreamContent(stream), "file", imagen.FileName);

    var r = await http.PostAsync("http://localhost:8080/api/extraer", form);
    r.EnsureSuccessStatusCode();

    using var doc = JsonDocument.Parse(await r.Content.ReadAsStringAsync());
    return doc.RootElement.GetProperty("datos");
}
```

---

## Consideraciones de seguridad

- **Bind a 127.0.0.1**, no `0.0.0.0` — el servicio solo debe ser accesible desde el mismo host
- **No usar `allow_origins=["*"]`** — especificar el origen exacto de la API consumidora
- **Token interno compartido** entre la API C# y el servicio Python para endpoints de escritura
- **Validar el tipo MIME** de la imagen con `file.content_type.startswith("image/")`
- **Límite de tamaño** de imagen (10 MB en el ejemplo) — FastAPI no tiene límite por defecto
- **Nunca hardcodear API keys** — usar `.env` excluido de git

## Consideraciones de UX

- **El campo `encontrado: false`** en el prompt evita que el modelo invente datos cuando
  la imagen no es una factura — mucho mejor que recibir un JSON lleno de nulls sin saber por qué
- **`modelo_disponible()`** solo verifica si el servicio responde, no si el modelo está cargado;
  para Ollama, la primera request puede tardar mientras carga el modelo en GPU
- **Separar `digitalizadorOnline` de `modeloListo`** en el consumidor C# permite mostrar
  estados distintos en la UI: "servicio caído" vs "servicio activo pero modelo no listo"

## run.bat — arranque en Windows

```bat
@echo off
cd /d "%~dp0"
if not exist ".env" (
    echo ERROR: Falta el archivo .env. Copia .env.example y configura las API keys.
    pause
    exit /b 1
)
call venv\Scripts\activate.bat 2>nul || python -m venv venv && call venv\Scripts\activate.bat
pip install -r requirements.txt -q
python main.py
```
