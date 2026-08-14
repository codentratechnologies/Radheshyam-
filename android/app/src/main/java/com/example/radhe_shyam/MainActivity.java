package com.example.radhe_shyam;

import android.content.Intent;
import android.net.Uri;
import android.widget.Toast;

import androidx.core.content.FileProvider;

import java.io.File;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {

    private static final String CHANNEL = "com.example.radhe_shyam/whatsapp";

    @Override
    public void configureFlutterEngine(FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);

        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
            .setMethodCallHandler((call, result) -> {
                if (call.method.equals("shareToWhatsApp")) {
                    String filePath = call.argument("filePath");
                    String text = call.argument("text");
                    String phone = call.argument("phone"); // e.g. "919876543210" (with country code)

                    try {
                        File pdfFile = new File(filePath);
                        Uri contentUri = FileProvider.getUriForFile(
                            this,
                            getPackageName() + ".fileprovider",
                            pdfFile
                        );

                        // Try to open a specific WhatsApp chat with the phone number
                        // and pre-attach the PDF via ACTION_SEND. Bypasses resolveActivity
                        // package visibility constraints by using try-catch blocks directly.
                        Intent intent = new Intent(Intent.ACTION_SEND);
                        intent.setType("application/pdf");
                        intent.putExtra(Intent.EXTRA_STREAM, contentUri);
                        intent.putExtra(Intent.EXTRA_TEXT, text);
                        intent.putExtra("jid", phone + "@s.whatsapp.net");
                        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                        
                        try {
                            // Try standard WhatsApp first
                            intent.setPackage("com.whatsapp");
                            startActivity(intent);
                            result.success(true);
                        } catch (Exception e1) {
                            try {
                                // Fallback to WhatsApp Business
                                intent.setPackage("com.whatsapp.w4b");
                                startActivity(intent);
                                result.success(true);
                            } catch (Exception e2) {
                                // Final fallback to wa.me deep link (web/app redirect, text only)
                                String encodedText = Uri.encode(text);
                                String waUrl = "https://wa.me/" + phone + "?text=" + encodedText;
                                Intent waIntent = new Intent(Intent.ACTION_VIEW, Uri.parse(waUrl));
                                startActivity(waIntent);
                                result.success(false);
                            }
                        }
                    } catch (Exception e) {
                        result.error("SHARE_FAILED", e.getMessage(), null);
                    }
                } else {
                    result.notImplemented();
                }
            });
    }
}
