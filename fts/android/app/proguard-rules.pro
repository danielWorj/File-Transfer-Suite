# ML Kit (lecture des QR codes via mobile_scanner).
# ML Kit instancie ses ComponentRegistrar par réflexion (constructeur sans
# argument). En release, R8 supprimait ces constructeurs
# (NoSuchMethodException: BarcodeRegistrar.<init>) : aucun composant n'était
# enregistré et BarcodeScanning.getClient() plantait avec
# « Attempt to invoke virtual method ... on a null object reference ».
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode_bundled.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_common.** { *; }
-keep class com.google.firebase.components.** { *; }
-dontwarn com.google.mlkit.**
