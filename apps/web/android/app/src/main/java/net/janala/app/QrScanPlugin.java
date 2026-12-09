package net.janala.app;

import android.Manifest;
import android.app.Activity;
import android.content.Intent;

import androidx.activity.result.ActivityResult;

import com.getcapacitor.JSObject;
import com.getcapacitor.PermissionState;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.ActivityCallback;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;
import com.google.zxing.integration.android.IntentIntegrator;
import com.google.zxing.integration.android.IntentResult;

@CapacitorPlugin(
    name = "JanalaQr",
    permissions = {
        @Permission(alias = "camera", strings = { Manifest.permission.CAMERA })
    }
)
public class QrScanPlugin extends Plugin {
    @PluginMethod
    public void scan(PluginCall call) {
        if (getPermissionState("camera") != PermissionState.GRANTED) {
            requestPermissionForAlias("camera", call, "onCameraPerm");
            return;
        }
        launchScanner(call);
    }

    @PermissionCallback
    private void onCameraPerm(PluginCall call) {
        if (getPermissionState("camera") == PermissionState.GRANTED) {
            launchScanner(call);
        } else {
            JSObject r = new JSObject();
            r.put("value", "");
            r.put("denied", true);
            call.resolve(r);
        }
    }

    private void launchScanner(PluginCall call) {
        Activity act = getActivity();
        if (act == null) {
            call.reject("No active screen");
            return;
        }
        IntentIntegrator integrator = new IntentIntegrator(act);
        integrator.setCaptureActivity(PortraitCaptureActivity.class);
        integrator.setDesiredBarcodeFormats(IntentIntegrator.QR_CODE);
        integrator.setPrompt("Point camera at Janala QR Code");
        integrator.setBeepEnabled(true);
        integrator.setOrientationLocked(true);
        integrator.setBarcodeImageEnabled(false);
        Intent intent = integrator.createScanIntent();
        startActivityForResult(call, intent, "onScanResult");
    }

    @ActivityCallback
    private void onScanResult(PluginCall call, ActivityResult result) {
        if (call == null) return;
        IntentResult parsed = IntentIntegrator.parseActivityResult(
            IntentIntegrator.REQUEST_CODE,
            result.getResultCode(),
            result.getData()
        );
        JSObject ret = new JSObject();
        ret.put("value", parsed != null && parsed.getContents() != null ? parsed.getContents() : "");
        call.resolve(ret);
    }
}
