using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;

// ============================================================
//  HONOR Magic Vs2 (VER-AN00) One-Click Root
//  MagicOS 9.0.0.187 / kernel 5.10.226-android12-9-gd118e0c61d77
//
//  Double-click, wait 3-5 minutes, done.
//  Root is TEMPORARY: after a reboot, run this again.
// ============================================================

namespace Vs2Root
{
    static class Program
    {
        static string _dir;
        static string _adb;
        static string _serial;
        static int _step;
        const int TotalSteps = 7;

        static void Main(string[] args)
        {
            Console.OutputEncoding = Encoding.UTF8;
            _dir = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
            _adb = ResolveAdb();

            Banner();
            try
            {
                if (!Step1_CheckAdb()) return;
                if (!Step2_FindDevice()) return;
                if (!Step3_CheckFirmware()) return;
                bool hasRoot = Step4_CheckRoot();
                if (!hasRoot && !Step5_Exploit()) return;
                if (!Step6_DeployAdblock()) return;
                Step7_Harden();
                Done();
            }
            catch (Exception ex)
            {
                Console.ForegroundColor = ConsoleColor.Red;
                Console.WriteLine();
                Console.WriteLine("  [X] Unexpected error: " + ex.Message);
                Console.ResetColor();
                Fail();
            }
            Pause();
        }

        // -------------------------------------------------- helpers
        // adb resolution order:
        //   1. adb.exe on PATH (normal SDK install)
        //   2. common install locations
        //   3. bundled bin/adb.exe (portable fallback)
        static string ResolveAdb()
        {
            var pathVar = Environment.GetEnvironmentVariable("PATH") ?? "";
            foreach (var p in pathVar.Split(';'))
            {
                if (string.IsNullOrWhiteSpace(p)) continue;
                try
                {
                    var c = Path.Combine(p.Trim(), "adb.exe");
                    if (File.Exists(c)) return c;
                }
                catch { }
            }

            var la = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            var pf = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
            string[] common =
            {
                Path.Combine(@"C:\Users\" + Environment.UserName, "software", "adb", "adb.exe"),
                @"C:\platform-tools\adb.exe",
                @"C:\adb\adb.exe",
                Path.Combine(la, "Android", "Sdk", "platform-tools", "adb.exe"),
                Path.Combine(pf, "platform-tools", "adb.exe")
            };
            foreach (var c in common)
                if (File.Exists(c)) return c;

            return Path.Combine(_dir, "bin", "adb.exe");
        }

        static void Banner()
        {
            Console.WriteLine();
            Console.ForegroundColor = ConsoleColor.Cyan;
            Console.WriteLine("  ============================================================");
            Console.WriteLine("    HONOR Magic Vs2  -  One-Click Root");
            Console.WriteLine("    MagicOS 9.0.0.187  /  kernel 5.10.226");
            Console.WriteLine("  ============================================================");
            Console.ResetColor();
            Console.WriteLine();
        }

        static void Ok(string msg) { Console.ForegroundColor = ConsoleColor.Green; Console.Write("  [OK] "); Console.ResetColor(); Console.WriteLine(msg); }
        static void Info(string msg) { Console.WriteLine("  " + msg); }
        static void Warn(string msg) { Console.ForegroundColor = ConsoleColor.Yellow; Console.WriteLine("  [!] " + msg); Console.ResetColor(); }
        static void Err(string msg) { Console.ForegroundColor = ConsoleColor.Red; Console.WriteLine("  [X] " + msg); Console.ResetColor(); }
        static void Head(string msg)
        {
            _step++;
            Console.WriteLine();
            Console.ForegroundColor = ConsoleColor.Cyan;
            Console.Write("  [" + _step + "/" + TotalSteps + "] ");
            Console.ResetColor();
            Console.WriteLine(msg);
        }

        static void Pause()
        {
            if (Console.IsInputRedirected) return;
            Console.WriteLine();
            Console.Write("  Press any key to exit . . . ");
            try { Console.ReadKey(true); } catch { }
            Console.WriteLine();
        }

        class Res { public int Code; public string Out; public string Err; }
        static Res Run(string exe, string args, int timeoutMs = 600000, bool echo = false)
        {
            var psi = new ProcessStartInfo(exe, args)
            {
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true,
                WorkingDirectory = _dir,
                StandardOutputEncoding = Encoding.UTF8,
                StandardErrorEncoding = Encoding.UTF8
            };
            var sb = new StringBuilder();
            var eb = new StringBuilder();
            using (var p = new Process())
            {
                p.StartInfo = psi;
                p.OutputDataReceived += (s, e) => { if (e.Data != null) { sb.AppendLine(e.Data); if (echo) Console.WriteLine("      " + e.Data); } };
                p.ErrorDataReceived += (s, e) => { if (e.Data != null) { eb.AppendLine(e.Data); if (echo) Console.WriteLine("      " + e.Data); } };
                p.Start();
                p.BeginOutputReadLine();
                p.BeginErrorReadLine();
                if (!p.WaitForExit(timeoutMs))
                {
                    try { p.Kill(); } catch { }
                    return new Res { Code = -1, Out = sb.ToString(), Err = "timeout" };
                }
                p.WaitForExit();
                return new Res { Code = p.ExitCode, Out = sb.ToString(), Err = eb.ToString() };
            }
        }

        static Res Adb(string args, int timeoutMs = 120000, bool echo = false)
        {
            string full = args;
            if (!string.IsNullOrEmpty(_serial) && !args.StartsWith("start-server") && !args.StartsWith("kill-server") && !args.StartsWith("devices"))
                full = "-s " + _serial + " " + args;
            return Run(_adb, full, timeoutMs, echo);
        }

        static Res Sh(string cmd, int timeoutMs = 120000, bool echo = false)
        {
            return Adb("shell " + Quote(cmd), timeoutMs, echo);
        }

        static Res ShSu(string cmd, int timeoutMs = 300000, bool echo = false)
        {
            return Adb("shell " + Quote("su -c " + Quote(cmd)), timeoutMs, echo);
        }

        static string Quote(string s) { return "\"" + s.Replace("\"", "\\\"") + "\""; }

        static bool Ask(string question)
        {
            if (Console.IsInputRedirected) return false;
            Console.WriteLine();
            Console.ForegroundColor = ConsoleColor.Yellow;
            Console.Write("  " + question + " [y/N] ");
            Console.ResetColor();
            var k = Console.ReadKey(true);
            Console.WriteLine(k.KeyChar);
            return k.Key == ConsoleKey.Y;
        }

        // -------------------------------------------------- steps
        static bool Step1_CheckAdb()
        {
            Head("Checking adb...");
            if (!File.Exists(_adb))
            {
                Err("adb.exe not found");
                Info("Install Android SDK platform-tools, or put adb.exe in:");
                Info("  " + Path.Combine(_dir, "bin"));
                Fail();
                return false;
            }
            Info("using " + _adb);
            Run(_adb, "kill-server", 15000);
            Run(_adb, "start-server", 30000);
            Thread.Sleep(1500);
            Ok("adb ready");
            return true;
        }

        static bool Step2_FindDevice()
        {
            Head("Looking for device...");
            var r = Run(_adb, "devices", 30000);
            var lines = r.Out.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
            foreach (var ln in lines)
            {
                if (ln.Trim().EndsWith("\tdevice") || ln.Trim().EndsWith(" device"))
                {
                    _serial = ln.Split('\t', ' ')[0].Trim();
                    break;
                }
            }
            if (string.IsNullOrEmpty(_serial))
            {
                Err("No device found");
                Console.WriteLine();
                Info("Check:");
                Info("  1) USB cable connected");
                Info("  2) Settings > System & updates > Developer options > USB debugging = ON");
                Info("  3) Tapped 'Allow' on the phone prompt");
                Console.WriteLine();
                Console.WriteLine(r.Out);
                Fail();
                return false;
            }
            Ok("device: " + _serial);
            return true;
        }

        static bool Step3_CheckFirmware()
        {
            Head("Checking firmware...");
            string ver = Sh("getprop ro.build.version.incremental").Out.Trim();
            string ker = Sh("uname -r").Out.Trim();
            Console.WriteLine();
            Info("ROM:    " + ver);
            Info("Kernel: " + ker);
            Console.WriteLine();

            const string expected = "5.10.226-android12-9-gd118e0c61d77";
            if (!ker.Contains(expected))
            {
                Warn("KERNEL MISMATCH");
                Info("expected: " + expected);
                Info("actual:   " + ker);
                Info("The system may have been updated. This package may not work.");
                Info("A failed attempt cannot brick the phone (reboot restores).");
                if (!Ask("Continue anyway?")) { Fail(); return false; }
            }
            else Ok("kernel matches");
            return true;
        }

        static bool Step4_CheckRoot()
        {
            Head("Checking root...");
            var r = ShSu("id");
            if (r.Code == 0 && r.Out.Contains("uid=0"))
            {
                Ok("already rooted - skipping exploit");
                return true;
            }
            Info("no root - will run exploit");
            return false;
        }

        static bool Step5_Exploit()
        {
            Head("Running GhostLock (~3 min, do NOT unplug)...");
            Console.WriteLine("  ------------------------------------------------------------");

            for (int attempt = 1; attempt <= 3; attempt++)
            {
                if (attempt > 1)
                {
                    Console.WriteLine();
                    Warn("attempt " + attempt + "/3 ...");
                }
                // run setup.sh via bash/sh from the ghostlock dir
                string gl = Path.Combine(_dir, "ghostlock");
                if (!RunGhostlock(gl)) Info("ghostlock exited abnormally");
                Thread.Sleep(3000);

                var chk = ShSu("id");
                if (chk.Code == 0 && chk.Out.Contains("uid=0"))
                {
                    Console.WriteLine("  ------------------------------------------------------------");
                    Ok("root acquired");
                    return true;
                }

                // device may have rebooted - wait for it
                Info("device not responding as root, waiting for it to settle...");
                if (!WaitBooted(180000)) break;
            }
            Console.WriteLine("  ------------------------------------------------------------");
            Err("exploit did not succeed after 3 attempts");
            Info("Reboot the phone, wait 2 minutes, then run this exe again.");
            Fail();
            return false;
        }

        // Locate a POSIX shell shipped with Git for Windows / MSYS2 and run
        // ghostlock/setup.sh inside the ghostlock directory.
        static bool RunGhostlock(string glDir)
        {
            string script = Path.Combine(glDir, "setup.sh");
            if (!File.Exists(script))
            {
                Err("ghostlock\\setup.sh not found");
                return false;
            }

            string sh = FindPosixShell();
            if (sh == null)
            {
                Err("No POSIX shell found (install Git for Windows)");
                Info("Or run ghostlock\\setup.sh manually with: sh setup.sh " + _serial);
                return false;
            }

            // use --cd-to-directory style invocation: bash accepts -c with cd
            string args = "-c \"cd \\\"" + glDir.Replace("\\", "/") + "\\\" && sh setup.sh " + _serial + "\"";
            var r = Run(sh, args, 900000, true);
            return r.Code == 0;
        }

        static string FindPosixShell()
        {
            string[] candidates =
            {
                @"C:\Program Files\Git\bin\bash.exe",
                @"C:\Program Files\Git\usr\bin\bash.exe",
                @"C:\Program Files (x86)\Git\bin\bash.exe",
                @"C:\msys64\usr\bin\bash.exe",
                @"C:\cygwin64\bin\bash.exe"
            };
            foreach (var c in candidates)
                if (File.Exists(c)) return c;

            var pathVar = Environment.GetEnvironmentVariable("PATH") ?? "";
            foreach (var p in pathVar.Split(';'))
            {
                if (string.IsNullOrWhiteSpace(p)) continue;
                try
                {
                    var c = Path.Combine(p.Trim(), "bash.exe");
                    if (File.Exists(c)) return c;
                }
                catch { }
            }
            return null;
        }

        static bool WaitBooted(int timeoutMs)
        {
            var sw = Stopwatch.StartNew();
            while (sw.ElapsedMilliseconds < timeoutMs)
            {
                var r = Run(_adb, "devices", 10000);
                bool online = r.Out.Contains("\tdevice");
                if (online)
                {
                    var b = Sh("getprop sys.boot_completed");
                    if (b.Out.Trim() == "1") return true;
                }
                Thread.Sleep(5000);
            }
            return false;
        }

        static bool Step6_DeployAdblock()
        {
            Head("Deploying adblock module...");
            string src = Path.Combine(_dir, "adblock");
            if (!Directory.Exists(src)) { Warn("adblock folder missing - skipped"); return true; }

            ShSu("mkdir -p /data/adb/modules/adblock_honor");
            int n = 0;
            foreach (var f in Directory.GetFiles(src))
            {
                string name = Path.GetFileName(f);
                Run(_adb, "-s " + _serial + " push \"" + f + "\" /data/local/tmp/" + name, 60000);
                ShSu("cp /data/local/tmp/" + name + " /data/adb/modules/adblock_honor/");
                n++;
            }
            ShSu("chmod 755 /data/adb/modules/adblock_honor/*.sh");
            ShSu("rm -f /data/adb/modules/adblock_honor/disable");
            ShSu("touch /data/adb/modules/bindhosts/disable 2>/dev/null");
            Ok(n + " files deployed");

            Info("applying DNS + IP rules...");
            var r = ShSu("sh /data/adb/modules/adblock_honor/late-load.sh");
            foreach (var ln in r.Out.Split('\n'))
                if (ln.Contains("adblock_honor")) Console.WriteLine("      " + ln.Trim());
            return true;
        }

        static void Step7_Harden()
        {
            Head("System hardening (OTA / red dot / scan)...");
            string h = Path.Combine(_dir, "harden.sh");
            if (!File.Exists(h)) { Warn("harden.sh missing - skipped"); return; }

            Run(_adb, "-s " + _serial + " push \"" + h + "\" /data/local/tmp/harden.sh", 60000);
            var r = ShSu("sh /data/local/tmp/harden.sh", 180000);
            foreach (var ln in r.Out.Split('\n'))
            {
                var t = ln.Trim();
                if (t.Length == 0) continue;
                if (t.Contains("OK") || t.Contains("disabled") || t.Contains("rules") || t.Contains("off") || t.Contains("root          :"))
                    Console.WriteLine("      " + t);
            }
            Ok("hardening applied");
        }

        static void Done()
        {
            Console.WriteLine();
            Console.ForegroundColor = ConsoleColor.Green;
            Console.WriteLine("  ============================================================");
            Console.WriteLine("    DONE");
            Console.WriteLine("  ============================================================");
            Console.ResetColor();
            Console.WriteLine();
            Info("Verify root:");
            Info("  adb -s " + _serial + " shell su -c id");
            Console.WriteLine();
            Info("Verify adblock (should show NO IP):");
            Info("  adb -s " + _serial + " shell ping -c1 -W2 ad.zijieapi.com");
            Console.WriteLine();
            Warn("Root is TEMPORARY. After a reboot, run this exe again.");
        }

        static void Fail()
        {
            Console.WriteLine();
            Console.ForegroundColor = ConsoleColor.Red;
            Console.WriteLine("  ------------------------------------------------------------");
            Console.WriteLine("   Not completed. Fix the issue above and run again.");
            Console.WriteLine("  ------------------------------------------------------------");
            Console.ResetColor();
        }
    }
}
