using System.IO;
using System.Runtime.InteropServices;
using Drawing = System.Drawing;
using Forms = System.Windows.Forms;

namespace ShotPaste.Windows.TestSupport;

internal sealed record ClipboardBackup(Forms.DataObject Data, bool HadData)
{
    internal static ClipboardBackup Capture()
    {
        var source = Forms.Clipboard.GetDataObject();
        var backup = new Forms.DataObject();
        if (source is null) return new ClipboardBackup(backup, false);
        var formats = source.GetFormats(autoConvert: false);
        var copied = 0;
        foreach (var format in formats)
        {
            try
            {
                var value = CloneClipboardValue(source.GetData(format, autoConvert: false));
                if (value is null) continue;
                backup.SetData(format, autoConvert: false, value);
                copied++;
            }
            catch (Exception exception) when (exception is ExternalException or IOException or UnauthorizedAccessException or ArgumentException)
            {
                // Continue materializing the remaining formats. We refuse to
                // overwrite the clipboard below if none can be made durable.
            }
        }
        if (formats.Length > 0 && copied == 0)
            throw new InvalidOperationException("The current clipboard uses formats that cannot be backed up safely for the desktop test.");
        return new ClipboardBackup(backup, copied > 0);
    }

    internal void Restore()
    {
        if (HadData) Forms.Clipboard.SetDataObject(Data, true);
        else Forms.Clipboard.Clear();
    }

    private static object? CloneClipboardValue(object? value)
    {
        return value switch
        {
            null => null,
            byte[] bytes => bytes.ToArray(),
            string text => text,
            string[] values => values.ToArray(),
            System.Collections.Specialized.StringCollection values => CloneStringCollection(values),
            Drawing.Image image => new Drawing.Bitmap(image),
            MemoryStream stream => new MemoryStream(stream.ToArray(), writable: false),
            Stream stream => CloneStream(stream),
            ICloneable cloneable => cloneable.Clone(),
            int or uint or long or ulong or short or ushort or byte or sbyte or bool or float or double or decimal or DateTime => value,
            _ => null
        };
    }

    private static System.Collections.Specialized.StringCollection CloneStringCollection(
        System.Collections.Specialized.StringCollection source)
    {
        var clone = new System.Collections.Specialized.StringCollection();
        clone.AddRange(source.Cast<string>().ToArray());
        return clone;
    }

    private static MemoryStream CloneStream(Stream source)
    {
        var originalPosition = source.CanSeek ? source.Position : 0;
        if (source.CanSeek) source.Position = 0;
        var clone = new MemoryStream();
        source.CopyTo(clone);
        clone.Position = 0;
        if (source.CanSeek) source.Position = originalPosition;
        return clone;
    }
}
