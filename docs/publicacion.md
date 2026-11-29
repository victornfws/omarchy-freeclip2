# Publicar en el marketplace de Omarchy

Requisitos que pide el marketplace y cómo los cumple este repo:

| Requisito | Estado |
|---|---|
| Repo público en la raíz de GitHub | ✅ https://github.com/victornfws/omarchy-freeclip2 |
| `manifest.json` en la raíz | ✅ |
| README raíz con instalación y desinstalación | ✅ |
| Licencia en la raíz | ✅ MIT |
| Dependencias externas documentadas | ✅ `python3`, BlueZ |
| ID único fuera de `omarchy.*` | ⚠️ cambiar `io.github.victornfws.freeclip2` por el tuyo real |
| `preview.png` en la raíz | ✅ |

## Antes de publicar

1. **Cambiar el id** en `manifest.json` por `io.github.<tu-usuario>.freeclip2`.
   Buscarlo también en `Panel.qml` (`moduleName`, `ipcTarget`, `ShellIpc`) y en
   `docs/`.
2. Quitar `context.txt` (nota personal del inicio del proyecto).
3. `git init && git add -A && git commit -m "v1.0.0"`
4. Crear el repo en GitHub y empujar.
5. Probar la instalación real, sin symlink:
   ```bash
   omarchy plugin add https://github.com/victornfws/omarchy-freeclip2 --enable
   cd ~/.config/omarchy/plugins/io.github.<tu-usuario>.freeclip2 && ./setup
   ```

## Enviar la propuesta

```bash
cat > /tmp/omarchy-plugin-submission.md <<'BODY'
### Repository URL

https://github.com/victornfws/omarchy-freeclip2

### Category

Widgets

### Tags

bar, media, system

### Suggest a missing tag

_No response_

### Maintainer notes

Widget de barra para los HUAWEI FreeClip 2: batería por audífono y estuche,
ecualizador y gestos, leídos y escritos por el protocolo SPP del fabricante.
Documenta los comandos verificados en hardware real y las limitaciones
conocidas (sin ANC por diseño open-ear; el audio espacial no es viable en
Linux porque el renderizado ocurre en la app del teléfono).

### Submission checklist

- [x] The repository is public and contains installation and removal instructions.
- [x] I have documented the plugin license and any external dependencies.
- [x] I confirm that I own or have permission to submit this plugin and its preview assets.
- [x] The plugin does not overwrite user configuration without explicit consent.
- [x] I understand that approval is for listing and is not a security review.
BODY

gh issue create --repo omacom/omarchy-plugin-marketplace \
  --title "[Plugin]: HUAWEI FreeClip 2" \
  --body-file /tmp/omarchy-plugin-submission.md
```

El checklist debe llevarlo **revisado y confirmado por ti**: son afirmaciones de
propiedad y consentimiento, no una formalidad que se pueda marcar a ciegas.
