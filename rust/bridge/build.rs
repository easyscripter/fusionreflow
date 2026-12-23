fn main() {
    println!("cargo::rustc-check-cfg=cfg(pdf_real)");
    println!("cargo::rerun-if-env-changed=FUSIONREFLOW_CONVERTER_DIR");
    if std::env::var("FUSIONREFLOW_CONVERTER_DIR").is_ok_and(|v| !v.trim().is_empty()) {
        println!("cargo::rustc-cfg=pdf_real");
    }
}
