using System.Runtime.InteropServices;

namespace OtsuGui;

internal static class NativeCpp
{
    [DllImport("OtsuCpp.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern void OtsuHistogramRows(IntPtr data, int width, int stride, int y0, int y1, uint[] hist);
    [DllImport("OtsuCpp.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern void OtsuThresholdRows(IntPtr data, int width, int stride, int y0, int y1, int t);
}

internal static class NativeAsm
{
    [DllImport("OtsuAsm.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern void OtsuHistogramRows(IntPtr data, int width, int stride, int y0, int y1, uint[] hist);
    [DllImport("OtsuAsm.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern void OtsuThresholdRows(IntPtr data, int width, int stride, int y0, int y1, int t);
}

internal static class OtsuPipeline
{
    // Zwraca prog Otsu. Obraz w 'data' (BGR, wiersze po 'stride' bajtow) zostaje zbinaryzowany.
    public static int Run(bool useAsm, IntPtr data, int width, int height, int stride, int threads)
    {
        threads = Math.Clamp(threads, 1, Math.Min(64, height));

        // Zrownowazony podzial wierszy (np. 7 watkow): pierwsze 'extra' dostaja o 1 wiersz wiecej
        var rows = new int[threads + 1];
        int baseRows = height / threads, extra = height % threads;
        for (int i = 0; i < threads; i++)
            rows[i + 1] = rows[i] + baseRows + (i < extra ? 1 : 0);

        var hists = new uint[threads][];
        RunParallel(threads, i =>
        {
            var h = new uint[256];                 // histogram lokalny dla watku
            if (useAsm) NativeAsm.OtsuHistogramRows(data, width, stride, rows[i], rows[i + 1], h);
            else NativeCpp.OtsuHistogramRows(data, width, stride, rows[i], rows[i + 1], h);
            hists[i] = h;
        });

        var total = new uint[256];
        for (int i = 0; i < threads; i++)
            for (int b = 0; b < 256; b++)
                total[b] += hists[i][b];

        int t = Threshold(total, (ulong)width * (ulong)height);

        RunParallel(threads, i =>
        {
            if (useAsm) NativeAsm.OtsuThresholdRows(data, width, stride, rows[i], rows[i + 1], t);
            else NativeCpp.OtsuThresholdRows(data, width, stride, rows[i], rows[i + 1], t);
        });
        return t;
    }

    private static void RunParallel(int threads, Action<int> work)
    {
        var th = new Thread[threads - 1];
        for (int i = 1; i < threads; i++)
        {
            int idx = i;
            th[i - 1] = new Thread(() => work(idx));
            th[i - 1].Start();
        }
        work(0);
        foreach (var t in th) t.Join();
    }

    // Wariancja miedzyklasowa, tylko 256 iteracji
    private static int Threshold(uint[] h, ulong total)
    {
        ulong sumAll = 0;
        for (int i = 0; i < 256; i++) sumAll += (ulong)i * h[i];

        ulong wB = 0, sumB = 0;
        double best = -1.0;
        int bestT = 0;
        for (int t = 0; t < 256; t++)
        {
            wB += h[t];
            if (wB == 0) continue;
            ulong wF = total - wB;
            if (wF == 0) break;
            sumB += (ulong)t * h[t];
            double mB = (double)sumB / wB;
            double mF = (double)(sumAll - sumB) / wF;
            double between = (double)wB * (double)wF * (mB - mF) * (mB - mF);
            if (between > best) { best = between; bestT = t; }
        }
        return bestT;
    }
}