// iOS 16 added a retain and a release for each register.
.macro pair register
.globl _objc_retain_x\register
.p2align 2
_objc_retain_x\register:
    mov x0, x\register
    b _objc_retain

.globl _objc_release_x\register
.p2align 2
_objc_release_x\register:
    mov x0, x\register
    b _objc_release
.endm

.text
.irp number, 1,2,3,4,5,6,8,9,15,19,20,21,22,23,24,25,26,27,28
pair \number
.endr

.globl _objc_claimAutoreleasedReturnValue
.p2align 2
_objc_claimAutoreleasedReturnValue:
    b _objc_retainAutoreleasedReturnValue
