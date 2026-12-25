//! A local wakeup carries no task data. SQLite remains authoritative.
//! Delayed or missing notifications fall back to a bounded recheck.
use std::time::Duration;

#[cfg(target_os = "macos")]
mod mac {
    use libc::{c_char, c_int};
    use sha2::{Digest, Sha256};
    use std::ffi::CString;
    use std::time::Duration;

    unsafe extern "C" {
        fn notify_register_file_descriptor(
            name: *const c_char,
            fd: *mut c_int,
            flags: c_int,
            token: *mut c_int,
        ) -> u32;
        fn notify_cancel(token: c_int) -> u32;
    }

    pub fn channel(id: &str) -> CString {
        CString::new(format!("cl.telarmux.peer.{:x}", Sha256::digest(id))).unwrap()
    }

    pub struct Wake {
        fd: c_int,
        token: c_int,
    }

    impl Wake {
        pub fn new(id: &str) -> Option<Self> {
            let (mut fd, mut token) = (-1, -1);
            // SAFETY: the name and both output slots are valid for the call.
            let result = unsafe {
                notify_register_file_descriptor(channel(id).as_ptr(), &mut fd, 0, &mut token)
            };
            if result == 0 {
                Some(Self { fd, token })
            } else {
                None
            }
        }

        pub fn wait(&self, duration: Duration) -> bool {
            let mut p = libc::pollfd {
                fd: self.fd,
                events: libc::POLLIN,
                revents: 0,
            };
            // SAFETY: one owned subscription, one poll slot, one 32-bit
            // notification. No other reader can consume this descriptor.
            unsafe {
                let n = libc::poll(
                    &mut p,
                    1,
                    duration.as_nanos().div_ceil(1_000_000).min(1000) as c_int,
                );
                if n == 0 {
                    return true;
                }
                let mut token = [0u8; 4];
                n > 0
                    && p.revents & libc::POLLIN != 0
                    && libc::read(self.fd, token.as_mut_ptr().cast(), 4) == 4
            }
        }
    }

    impl Drop for Wake {
        fn drop(&mut self) {
            // SAFETY: notify_cancel releases this token and closes its fd.
            unsafe {
                notify_cancel(self.token);
            }
        }
    }
}
#[cfg(target_os = "macos")]
pub use mac::Wake;
#[cfg(not(target_os = "macos"))]
pub struct Wake;
#[cfg(not(target_os = "macos"))]
impl Wake {
    pub fn new(_: &str) -> Option<Self> {
        None
    }
    pub fn wait(&self, _: Duration) -> bool {
        false
    }
}

pub fn local(name: &std::ffi::CStr) {
    #[cfg(target_os = "macos")]
    {
        unsafe extern "C" {
            fn notify_post(name: *const libc::c_char) -> u32;
        }
        // SAFETY: the C string remains alive for the synchronous call.
        unsafe {
            notify_post(name.as_ptr());
        }
    }
    #[cfg(not(target_os = "macos"))]
    let _ = name;
}

pub fn post(_id: &str) {
    #[cfg(target_os = "macos")]
    local(&mac::channel(_id));
}

pub fn wait(watcher: Option<&Wake>, duration: Duration) {
    if !watcher.is_some_and(|w| w.wait(duration)) {
        std::thread::sleep(Duration::from_millis(125).min(duration));
    }
}
