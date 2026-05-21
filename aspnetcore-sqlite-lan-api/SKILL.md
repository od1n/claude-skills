---
name: aspnetcore-sqlite-lan-api
description: >
  Patrón completo para crear una API LAN con ASP.NET Core 8 Minimal API que comparte
  una base de datos SQLite con una aplicación WinForms existente, sirve un portal web
  SPA móvil con JWT en cookies, y expone endpoints REST internos. Usar esta skill cuando:
  el usuario quiere agregar un portal web a un sistema de escritorio WinForms, necesita
  crear endpoints API sobre una BD SQLite existente, quiere autenticación JWT para una
  API interna, necesita el patrón Db.Conn() con WAL mode y busy_timeout, quiere crear
  tablas nuevas sin romper el esquema WinForms (EnsureXxx pattern), o necesita servir
  archivos estáticos (HTML/JS/CSS) desde la misma API.
---

# ASP.NET Core 8 + SQLite compartida con WinForms — API LAN

Este patrón permite añadir un portal web y API REST a un sistema de escritorio WinForms
que ya tiene su base de datos SQLite, sin modificar el esquema existente ni la aplicación
de escritorio. La API y WinForms leen/escriben la misma BD concurrentemente (WAL mode).

---

## Estructura del proyecto

```
MiSistema/                          ← proyecto WinForms existente
  DB.cs                             ← lógica BD existente (no tocar)
  MiSistema.sln

MiSistema.Api/                      ← nuevo proyecto API
  Program.cs
  Db.cs                             ← solo lectura/escritura compartida
  Auth/
    TokenService.cs
    SesionesActivas.cs
  Endpoints/
    AuthEndpoints.cs
    DashboardEndpoints.cs
    MiModuloEndpoints.cs
  wwwroot/
    index.html                      ← login SPA
    css/
      app.css
    js/
      app.js                        ← Auth, apiGet, renderNav, renderTopbar
    pages/
      dashboard.html
      mi-modulo.html
    js/pages/
      dashboard.js
      mi-modulo.js
```

---

## Program.cs — configuración mínima

```csharp
using MiSistema.Api;
using MiSistema.Api.Endpoints;

var builder = WebApplication.CreateBuilder(args);

// Leer ruta de BD desde appsettings.json o variable de entorno
var rutaBD = builder.Configuration["RutaBD"]
    ?? Path.Combine(AppContext.BaseDirectory, "..", "MiSistema.db");

Db.Inicializar(rutaBD);

// JWT con cookie httpOnly
builder.Services.AddAuthentication("Bearer")
    .AddJwtBearer("Bearer", opt => {
        opt.TokenValidationParameters = TokenService.Parametros();
        opt.Events = new() {
            OnMessageReceived = ctx => {
                ctx.Token = ctx.Request.Cookies["sg_token"];
                return Task.CompletedTask;
            }
        };
    });
builder.Services.AddAuthorization();

// Rate limiting (ejemplo: 10 req/s global)
builder.Services.AddRateLimiter(o => o.AddFixedWindowLimiter("global",
    opt => { opt.PermitLimit = 10; opt.Window = TimeSpan.FromSeconds(1); }));

var app = builder.Build();

// HTTPS en desarrollo (certificado auto-firmado LAN)
if (app.Environment.IsDevelopment())
    app.UseDeveloperExceptionPage();

app.UseDefaultFiles();          // sirve index.html para "/"
app.UseStaticFiles();           // sirve wwwroot/

app.UseAuthentication();
app.UseAuthorization();
app.UseRateLimiter();

// Crear tablas nuevas que la API necesita (sin tocar esquema WinForms)
Db.EnsureSesionesActivas();
Db.EnsureMiTablaExtra();

// Registrar endpoints
app.MapAuthEndpoints();
app.MapDashboardEndpoints();
app.MapMiModuloEndpoints();

app.Run("https://localhost:5443");
```

---

## Db.cs — conexión compartida con WAL mode

El truco es abrir cada conexión con `PRAGMA journal_mode=WAL` para que WinForms
y la API puedan escribir concurrentemente sin bloquearse (SQLite WAL permite
múltiples lectores + un escritor simultáneo).

```csharp
using Microsoft.Data.Sqlite;

namespace MiSistema.Api;

public static class Db
{
    private static string? _ruta;

    public static void Inicializar(string ruta)
    {
        _ruta = ruta;
        if (!File.Exists(ruta))
            throw new FileNotFoundException($"BD no encontrada: {ruta}");
    }

    public static SqliteConnection Conn()
    {
        if (_ruta is null) throw new InvalidOperationException("BD no inicializada.");
        var conn = new SqliteConnection($"Data Source={_ruta};");
        conn.Open();
        using var cmd = conn.CreateCommand();
        // WAL: múltiples lectores concurrentes con WinForms
        // busy_timeout: esperar hasta 3s antes de SQLITE_BUSY
        // foreign_keys: ON por defecto está apagado en SQLite
        cmd.CommandText = "PRAGMA journal_mode=WAL; PRAGMA busy_timeout=3000; PRAGMA foreign_keys=ON;";
        cmd.ExecuteNonQuery();
        return conn;
    }

    // ── Helpers de lectura segura de tipos ───────────────────────────────────
    // Usar siempre estos helpers en lugar de r.GetString(i) directamente,
    // porque SQLite puede devolver DBNull incluso en columnas NOT NULL si el
    // valor fue insertado sin el campo.
    public static string S(SqliteDataReader r, int i)
        => r.IsDBNull(i) ? "" : r.GetString(i);
    public static decimal D(SqliteDataReader r, int i)
        => r.IsDBNull(i) ? 0m : (decimal)r.GetDouble(i);
    public static int I(SqliteDataReader r, int i)
        => r.IsDBNull(i) ? 0 : r.GetInt32(i);

    // ── EnsureXxx: crear tablas que solo la API necesita ─────────────────────
    // Idempotentes: CREATE TABLE IF NOT EXISTS. Llamar al arranque en Program.cs.
    // Nunca modificar tablas del esquema WinForms desde aquí.
    public static void EnsureSesionesActivas()
    {
        try {
            using var c = Conn();
            using var cmd = c.CreateCommand();
            cmd.CommandText = @"
                CREATE TABLE IF NOT EXISTS SesionesActivas (
                    Jti           TEXT PRIMARY KEY,
                    IdUsuario     INTEGER NOT NULL,
                    NombreUsuario TEXT NOT NULL,
                    IpEmision     TEXT,
                    FechaEmision  TEXT NOT NULL,
                    FechaExpira   TEXT NOT NULL,
                    FechaRevoca   TEXT
                );";
            cmd.ExecuteNonQuery();
        } catch (Exception ex) {
            Console.WriteLine($"[API] WARN EnsureSesionesActivas: {ex.Message}");
        }
    }

    public static void EnsureMiTablaExtra()
    {
        // Patrón para tablas de soporte que solo usa la API
        try {
            using var c = Conn();
            using var cmd = c.CreateCommand();
            cmd.CommandText = @"
                CREATE TABLE IF NOT EXISTS MiTablaExtra (
                    Id     INTEGER PRIMARY KEY AUTOINCREMENT,
                    Clave  TEXT NOT NULL UNIQUE,
                    Valor  TEXT NOT NULL
                );
                INSERT OR IGNORE INTO MiTablaExtra (Clave, Valor)
                VALUES ('config_default', 'valor');";
            cmd.ExecuteNonQuery();
        } catch (Exception ex) {
            Console.WriteLine($"[API] WARN EnsureMiTablaExtra: {ex.Message}");
        }
    }

    // ── Config clave/valor ────────────────────────────────────────────────────
    public static string GetConfig(string clave, string defaultVal = "")
    {
        try {
            using var c = Conn();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "SELECT Valor FROM MiTablaExtra WHERE Clave = @k;";
            cmd.Parameters.AddWithValue("@k", clave);
            var val = cmd.ExecuteScalar();
            return val is null || val is DBNull ? defaultVal : val.ToString()!;
        } catch { return defaultVal; }
    }

    public static void SetConfig(string clave, string valor)
    {
        using var c = Conn();
        using var cmd = c.CreateCommand();
        cmd.CommandText = @"
            INSERT INTO MiTablaExtra (Clave, Valor) VALUES (@k, @v)
            ON CONFLICT(Clave) DO UPDATE SET Valor = @v;";
        cmd.Parameters.AddWithValue("@k", clave);
        cmd.Parameters.AddWithValue("@v", valor);
        cmd.ExecuteNonQuery();
    }
}
```

---

## Endpoint típico — patrón MapXxxEndpoints

```csharp
using System.Text;
using System.Text.Json;

namespace MiSistema.Api.Endpoints;

public static class MiModuloEndpoints
{
    public static void MapMiModuloEndpoints(this WebApplication app)
    {
        // GET con filtros opcionales
        app.MapGet("/api/mi-modulo", (string? desde, string? hasta, int? categoriaId) =>
        {
            var lista = new List<object>();
            using var c   = Db.Conn();
            using var cmd = c.CreateCommand();

            var sb = new StringBuilder(@"
                SELECT t.Id, t.Fecha, t.Descripcion, c.Nombre AS Categoria,
                       COALESCE(t.MontoUSD, 0) AS MontoUSD
                FROM MiTabla t
                LEFT JOIN Categorias c ON c.Id = t.IdCategoria
                WHERE 1=1");

            if (!string.IsNullOrWhiteSpace(desde))
            { sb.Append(" AND t.Fecha >= @d"); cmd.Parameters.AddWithValue("@d", desde!.Trim()); }
            if (!string.IsNullOrWhiteSpace(hasta))
            { sb.Append(" AND t.Fecha <= @h"); cmd.Parameters.AddWithValue("@h", hasta!.Trim()); }
            if (categoriaId.HasValue)
            { sb.Append(" AND t.IdCategoria = @c"); cmd.Parameters.AddWithValue("@c", categoriaId.Value); }

            sb.Append(" ORDER BY t.Fecha DESC, t.Id DESC LIMIT 500");
            cmd.CommandText = sb.ToString();

            using var r = cmd.ExecuteReader();
            while (r.Read())
                lista.Add(new {
                    id          = r.GetInt32(0),
                    fecha       = Db.S(r, 1),
                    descripcion = Db.S(r, 2),
                    categoria   = Db.S(r, 3),
                    montoUSD    = Db.D(r, 4)
                });

            return Results.Ok(lista);
        }).RequireAuthorization();

        // POST — insertar y devolver el nuevo ID
        app.MapPost("/api/mi-modulo", async (HttpContext ctx) =>
        {
            using var doc = await JsonDocument.ParseAsync(ctx.Request.Body);
            var root = doc.RootElement;

            var descripcion = root.GetProperty("descripcion").GetString() ?? "";
            var monto       = root.TryGetProperty("monto", out var m) ? m.GetDecimal() : 0m;
            var fecha       = root.TryGetProperty("fecha", out var f) ? f.GetString() : DateTime.Today.ToString("yyyy-MM-dd");

            if (string.IsNullOrWhiteSpace(descripcion))
                return Results.BadRequest(new { error = "La descripción es obligatoria." });

            using var c   = Db.Conn();
            using var cmd = c.CreateCommand();
            cmd.CommandText = @"
                INSERT INTO MiTabla (Fecha, Descripcion, MontoUSD)
                VALUES (@f, @d, @m);
                SELECT last_insert_rowid();";
            cmd.Parameters.AddWithValue("@f", fecha);
            cmd.Parameters.AddWithValue("@d", descripcion);
            cmd.Parameters.AddWithValue("@m", (double)monto);

            var id = Convert.ToInt32(cmd.ExecuteScalar());
            return Results.Ok(new { id, mensaje = "Guardado correctamente." });
        }).RequireAuthorization();
    }
}
```

---

## app.js — Auth, apiGet y nav del portal SPA

El portal usa vanilla JS con un singleton `Auth` que guarda el JWT en cookie httpOnly
(lo pone el servidor) y un objeto que guarda los datos del usuario en localStorage.

```js
// ── Auth ──────────────────────────────────────────────────────────────────────
const Auth = {
    _user: null,

    async login(usuario, contrasena) {
        const res = await fetch('/api/login', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ usuario, contrasena })
        });
        if (!res.ok) throw new Error((await res.json()).error || 'Error de login');
        const data = await res.json();
        localStorage.setItem('sg_user', JSON.stringify(data.usuario));
        this._user = data.usuario;
        return data;
    },

    logout() {
        fetch('/api/logout', { method: 'POST', credentials: 'include' }).catch(() => {});
        localStorage.removeItem('sg_user');
        location.href = '/index.html';
    },

    getUser() {
        if (!this._user) {
            const s = localStorage.getItem('sg_user');
            this._user = s ? JSON.parse(s) : null;
        }
        return this._user;
    },

    requireAuth() {
        if (!this.getUser()) { location.href = '/index.html'; return false; }
        return true;
    }
};

// ── apiGet — fetch con credenciales ───────────────────────────────────────────
async function apiGet(url) {
    const r = await fetch(url, { credentials: 'include' });
    if (r.status === 401) { Auth.logout(); throw new Error('Sesión expirada'); }
    if (!r.ok) {
        const e = await r.json().catch(() => ({}));
        throw new Error(e.error || `Error ${r.status}`);
    }
    return r.json();
}

// ── renderNav — barra de navegación inferior ───────────────────────────────────
function renderNav(activa) {
    const items = [
        { id: 'dashboard',  icon: '◉', label: 'Inicio',   href: '/pages/dashboard.html' },
        { id: 'mi-modulo',  icon: '▤', label: 'Módulo',   href: '/pages/mi-modulo.html' },
        // agregar más según el sistema
    ];
    return `
    <nav class="bottom-nav" role="navigation">
        ${items.map(i => `
            <a href="${i.href}" class="nav-btn ${activa === i.id ? 'active' : ''}">
                <span class="icon">${i.icon}</span>
                <span>${i.label}</span>
            </a>`).join('')}
    </nav>`;
}

// ── renderTopbar ───────────────────────────────────────────────────────────────
function renderTopbar(titulo) {
    const user = Auth.getUser();
    return `
    <header class="topbar">
        <span class="topbar-title">⚙ ${titulo}</span>
        <div class="topbar-user">
            <span>${user?.nombreCompleto || user?.nombreUsuario || ''}</span>
            <button onclick="Auth.logout()" title="Cerrar sesión">⏻</button>
        </div>
    </header>`;
}
```

---

## Patrón de página JS

Cada página del portal sigue el mismo patrón:

```js
// mi-modulo.js
'use strict';

let datos = [];

async function init() {
    if (!Auth.requireAuth()) return;

    // 1. Renderizar shell (topbar + contenido + nav)
    document.getElementById('app').innerHTML = buildShell();
    renderTopbar('Mi Módulo');
    document.getElementById('app').insertAdjacentHTML('beforeend', renderNav('mi-modulo'));

    // 2. Cargar datos
    await cargar();

    // 3. Registrar eventos
    document.getElementById('btnNuevo').addEventListener('click', abrirFormulario);
}

function buildShell() {
    return `
    <div style="padding:1rem 1rem 5rem">
      <div id="contenido" class="el-empty">
        <div class="spinner" style="margin:0 auto 8px"></div>Cargando…
      </div>
    </div>`;
}

async function cargar() {
    try {
        datos = await apiGet('/api/mi-modulo');
        renderTabla();
    } catch (ex) {
        document.getElementById('contenido').innerHTML =
            `<div style="color:var(--rojo)">⚠ Error: ${ex.message}</div>`;
    }
}

init();
```

---

## appsettings.json — configuración mínima

```json
{
  "RutaBD": "C:\\Ruta\\Al\\Sistema\\MiSistema.db",
  "Jwt": {
    "Issuer": "MiSistema",
    "Audience": "MiSistema",
    "SecretKey": "cambiar-por-clave-de-256-bits-minimo-en-produccion"
  },
  "Logging": {
    "LogLevel": { "Default": "Warning" }
  }
}
```

---

## Certificado HTTPS auto-firmado para LAN

```bash
# Generar y confiar en certificado de desarrollo
dotnet dev-certs https --trust

# Arrancar la API
dotnet run --project MiSistema.Api --urls "https://localhost:5443"
```

Para que otros dispositivos en la LAN accedan sin warning de certificado,
usar la IP LAN y agregar el certificado a la store de los clientes,
o usar un proxy reverso (nginx) con un certificado de una CA interna.

---

## Consideraciones importantes

- **No usar `FromSqlRaw` con concatenación de strings** — siempre `cmd.Parameters.AddWithValue`
- **No modificar tablas WinForms desde la API** — solo `CREATE TABLE IF NOT EXISTS` para tablas nuevas
- **Siempre `Dispose()` las conexiones** — usar `using var c = Db.Conn()`
- **Transacciones para escrituras múltiples** — `using var tx = c.BeginTransaction()`
- **La cookie `sg_token` es httpOnly** — el JS no puede leerla, solo el servidor la usa para autenticar
- **`RequireAuthorization()`** en todos los endpoints excepto `/api/login` y archivos estáticos
