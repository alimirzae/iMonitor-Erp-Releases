# AiBOS Assistant lifecycle

ERP packages carry `BrowserExtension/manifest.json`, the extension files, `SETUP.html`, and
`Update-AiBOSAssistant.ps1`. Install/update keeps the unpacked extension at the stable
`<InstallRoot>\AiBOS-Assistant` path (normally `C:\ecomm\AiBOS-Assistant`).

- iMonitor v2.1.6 synchronizes after health success and on the already-current path.
- The unified web deployment manager synchronizes after activating and checking a healthy release.
- The extension manifest is copied last; a newer shared extension is retained when installing an older ERP channel.
- Assistant 0.11+ with its panel open checks its own local manifest each minute and requests reload when the file version advances.
- Existing browser settings and login live in Chrome/Edge storage and are not deleted.
- The packaged PowerShell helper can create Chrome/Edge extensions-page shortcuts and a local setup guide.
  Run interactively with `-OpenBrowserSetup` only when the user needs the setup window.
- First installation on unmanaged Windows is still Load unpacked. Silent self-hosted installation requires
  a managed environment, signed CRX and update manifest; neither browser profile files nor security protections are changed.
- No installed-server or Windows copy/shortcut test was performed from the Linux development environment.
  Validate the existing owner path and both browsers on Windows before calling this runtime-verified.

Official deployment constraints:
https://developer.chrome.com/docs/extensions/how-to/distribute
https://learn.microsoft.com/en-us/deployedge/microsoft-edge-manage-extensions-webstore
