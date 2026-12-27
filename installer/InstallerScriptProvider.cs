using System.Diagnostics;
using System.Reflection;

// The manager ships a CI-validated iMonitor installer, so repairing an old cache
// does not require GitHub access from the deployment server.
internal static class InstallerScriptProvider
{
    internal static async Task PrepareAsync(HttpClient http, string destination, bool isIMonitor, CancellationToken ct)
    {
        if (isIMonitor)
        {
            using var embedded = Assembly.GetExecutingAssembly().GetManifestResourceStream("AiBOS.Install-iMonitorERP.ps1")
                ?? throw new InvalidOperationException("Validated iMonitor installer is missing from this deployment manager. Reinstall the manager.");
            using var buffer = new MemoryStream();
            await embedded.CopyToAsync(buffer, ct);
            await ValidateAndReplaceAsync(destination, buffer.ToArray(), ct);
            return;
        }

        http.DefaultRequestHeaders.UserAgent.ParseAdd("ERP-Deployment-Manager/1.0");
        http.DefaultRequestHeaders.CacheControl = new() { NoCache = true, NoStore = true };
        try
        {
            var bytes = await http.GetByteArrayAsync("https://github.com/alimirzae/iMonitor-Erp-Releases/releases/download/posiran-erp-installer-v1.0.5/Install-PosiranERP-v1.0.5.ps1", ct);
            await ValidateAndReplaceAsync(destination, bytes, ct);
        }
        catch (Exception ex) when (ex is not OperationCanceledException && !ct.IsCancellationRequested && File.Exists(destination))
        {
            // An invalid cache must never be executed when a download fails.
            await ValidateAsync(destination, ct);
        }
    }

    private static async Task ValidateAndReplaceAsync(string destination, byte[] bytes, CancellationToken ct)
    {
        var temp = destination + "." + Guid.NewGuid().ToString("N") + ".candidate.ps1";
        try
        {
            await File.WriteAllBytesAsync(temp, bytes, ct);
            await ValidateAsync(temp, ct);
            File.Move(temp, destination, overwrite: true);
        }
        finally { if (File.Exists(temp)) File.Delete(temp); }
    }

    internal static async Task ValidateAsync(string path, CancellationToken ct)
    {
        var source = await File.ReadAllTextAsync(path, ct);
        if (!source.Contains("function Stop-ChannelHost", StringComparison.Ordinal) ||
            !source.Contains("Get-WebAppPoolState", StringComparison.Ordinal))
            throw new InvalidOperationException("Installer script failed its version contract.");

        var psi = new ProcessStartInfo
        {
            FileName = "powershell.exe", UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardOutput = true, RedirectStandardError = true
        };
        foreach (var arg in new[] { "-NoProfile", "-NonInteractive", "-Command",
            "$tokens=$null; $errors=$null; [void][System.Management.Automation.Language.Parser]::ParseFile($env:AIBOS_INSTALLER_CANDIDATE,[ref]$tokens,[ref]$errors); if($errors.Count -gt 0){ $errors | ForEach-Object { [Console]::Error.WriteLine($_.Message) }; exit 1 }; exit 0" })
            psi.ArgumentList.Add(arg);
        psi.Environment["AIBOS_INSTALLER_CANDIDATE"] = path;
        using var p = Process.Start(psi) ?? throw new InvalidOperationException("Could not start PowerShell parser.");
        var error = p.StandardError.ReadToEndAsync();
        var output = p.StandardOutput.ReadToEndAsync();
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
        timeout.CancelAfter(TimeSpan.FromSeconds(30));
        try { await p.WaitForExitAsync(timeout.Token); }
        catch { if (!p.HasExited) p.Kill(entireProcessTree: true); throw; }
        await output;
        var details = await error;
        if (p.ExitCode != 0) throw new InvalidOperationException("Installer PowerShell validation failed: " + details);
    }
}
