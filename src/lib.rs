use eframe::egui;
use std::sync::{Arc, Mutex};

const APP_NAME: &str = "Vnzalo";
const APP_VERSION: &str = env!("CARGO_PKG_VERSION");

#[derive(Default)]
struct ZaloClientState {
    status: String,
    qr_url: Option<String>,
}

struct VnzaloApp {
    rt: tokio::runtime::Runtime,
    state: Arc<Mutex<ZaloClientState>>,
}

impl VnzaloApp {
    fn new(_cc: &eframe::CreationContext<'_>) -> Self {
        let rt = tokio::runtime::Runtime::new().expect("tokio rt");
        let state = Arc::new(Mutex::new(ZaloClientState {
            status: format!("{APP_NAME} v{APP_VERSION} — tap GenQR to start"),
            qr_url: None,
        }));
        Self { rt, state }
    }

    fn trigger_qr_login(&self) {
        let state = Arc::clone(&self.state);
        self.rt.spawn(async move {
            if let Ok(mut s) = state.lock() {
                s.status = "Requesting id.zalo.me/account/authen/qr/generate...".into();
            }
            let client = reqwest::Client::new();
            let res = client
                .get("https://wpa.chat.zalo.me/api/login/getServerInfo")
                .send()
                .await;
            if let Ok(mut s) = state.lock() {
                s.status = match res {
                    Ok(r) => format!("getServerInfo HTTP {}", r.status()),
                    Err(e) => format!("Error: {e}"),
                };
            }
        });
    }
}

impl eframe::App for VnzaloApp {
    fn update(&mut self, ctx: &egui::Context, _frame: &mut eframe::Frame) {
        egui::CentralPanel::default().show(ctx, |ui| {
            ui.heading(format!("{APP_NAME} v{APP_VERSION}"));
            ui.separator();
            if ui.button("GenQR Login").clicked() {
                self.trigger_qr_login();
            }
            if let Ok(s) = self.state.lock() {
                ui.label(&s.status);
                if let Some(qr) = &s.qr_url {
                    ui.label(qr);
                }
            }
        });
    }
}

#[no_mangle]
pub extern "C" fn vnzalo_ios_main() {
    let options = eframe::NativeOptions::default();
    let _ = eframe::run_native(
        APP_NAME,
        options,
        Box::new(|cc| Ok(Box::new(VnzaloApp::new(cc)))),
    );
}
