package net.janala.app;

import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

/** Hands the page what ProblemLog kept (lib/problems.ts → takeNative). */
@CapacitorPlugin(name = "Problems")
public class ProblemsPlugin extends Plugin {
    @PluginMethod
    public void take(PluginCall call) {
        new Thread(() -> {
            JSObject r = new JSObject();
            try {
                r.put("notes", new JSArray(ProblemLog.take(getContext()).toString()));
            } catch (Exception e) {
                r.put("notes", new JSArray());
            }
            call.resolve(r);
        }).start();
    }
}
