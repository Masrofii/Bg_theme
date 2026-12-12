using System.Runtime.InteropServices;
using System.Text.RegularExpressions;

namespace Teshii.Infrastructure.Input;

public readonly record struct HotkeyDefinition(uint Modifiers, uint VirtualKey)
{
    public bool IsValid => VirtualKey != 0;
}

/// <summary>
/// Parses the small, explicit hotkey grammar used by the Start menu:
/// Ctrl/Control, Alt, Shift and Win modifiers plus A-Z, 0-9, F1-F12, Space,
/// Enter, Tab or Escape. Registration is attempted with RegisterHotKey; a
/// shortcut that Windows refuses is reported, never silently accepted.
/// </summary>
public static partial class HotkeyParser
{
    public const uint ModAlt = 0x0001;
    public const uint ModControl = 0x0002;
    public const uint ModShift = 0x0004;
    public const uint ModWin = 0x0008;

    public static bool TryParse(string? text, out HotkeyDefinition hotkey, out string error)
    {
        hotkey = default;
        error = string.Empty;

        if (string.IsNullOrWhiteSpace(text))
        {
            error = "Enter a shortcut such as Ctrl+Alt+Space.";
            return false;
        }

        var parts = text.Split('+', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        if (parts.Length < 2)
        {
            error = "A shortcut needs at least one modifier and a key.";
            return false;
        }

        uint modifiers = 0;
        for (var index = 0; index < parts.Length - 1; index++)
        {
            switch (parts[index].ToLowerInvariant())
            {
                case "ctrl":
                case "control":
                    modifiers |= ModControl;
                    break;
                case "alt":
                    modifiers |= ModAlt;
                    break;
                case "shift":
                    modifiers |= ModShift;
                    break;
                case "win":
                case "windows":
                    modifiers |= ModWin;
                    break;
                default:
                    error = $"Unknown modifier '{parts[index]}'.";
                    return false;
            }
        }

        var keyText = parts[^1];
        uint virtualKey;
        if (keyText.Length == 1 && char.IsLetter(keyText[0]))
        {
            virtualKey = char.ToUpperInvariant(keyText[0]);
        }
        else if (keyText.Length == 1 && char.IsDigit(keyText[0]))
        {
            virtualKey = keyText[0];
        }
        else if (keyText.Equals("space", StringComparison.OrdinalIgnoreCase))
        {
            virtualKey = 0x20;
        }
        else if (keyText.Equals("enter", StringComparison.OrdinalIgnoreCase))
        {
            virtualKey = 0x0D;
        }
        else if (keyText.Equals("tab", StringComparison.OrdinalIgnoreCase))
        {
            virtualKey = 0x09;
        }
        else if (FunctionKeyRegex().IsMatch(keyText))
        {
            var number = int.Parse(keyText[1..]);
            virtualKey = (uint)(0x70 + (number - 1));
        }
        else
        {
            error = $"Unsupported key '{keyText}'.";
            return false;
        }

        hotkey = new HotkeyDefinition(modifiers, virtualKey);
        return true;
    }

    public static string Format(HotkeyDefinition hotkey)
    {
        var parts = new List<string>();
        if ((hotkey.Modifiers & ModControl) != 0) parts.Add("Ctrl");
        if ((hotkey.Modifiers & ModAlt) != 0) parts.Add("Alt");
        if ((hotkey.Modifiers & ModShift) != 0) parts.Add("Shift");
        if ((hotkey.Modifiers & ModWin) != 0) parts.Add("Win");

        var key = hotkey.VirtualKey switch
        {
            0x20 => "Space",
            0x0D => "Enter",
            0x09 => "Tab",
            >= 0x70 and <= 0x7B => "F" + (hotkey.VirtualKey - 0x6F),
            _ => ((char)hotkey.VirtualKey).ToString()
        };
        parts.Add(key);
        return string.Join("+", parts);
    }

    public static bool TryRegister(IntPtr windowHandle, int id, HotkeyDefinition hotkey, out string error)
    {
        error = string.Empty;
        if (windowHandle == IntPtr.Zero)
        {
            error = "The studio window is not ready to register a shortcut.";
            return false;
        }

        if (!RegisterHotKey(windowHandle, id, hotkey.Modifiers, hotkey.VirtualKey))
        {
            error = "Windows refused the shortcut. Another application may already own it.";
            return false;
        }

        return true;
    }

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    [GeneratedRegex(@"^[Ff](?:[1-9]|1[0-2])$", RegexOptions.CultureInvariant)]
    private static partial Regex FunctionKeyRegex();
}
