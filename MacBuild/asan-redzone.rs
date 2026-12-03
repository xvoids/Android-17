use std::ffi::c_void;
unsafe extern "C" { fn __asan_address_is_poisoned(p: *const c_void) -> i32; }
fn main() {
    let allocation = Box::new([0u8; 32]);
    let first = allocation.as_ptr();
    unsafe {
        assert_eq!(__asan_address_is_poisoned(first.cast()), 0);
        assert_ne!(__asan_address_is_poisoned(first.add(32).cast()), 0);
    }
    println!("ASan verified live allocation and redzone");
}
