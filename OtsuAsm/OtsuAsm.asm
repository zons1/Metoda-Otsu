; OtsuAsm.asm - x64 MASM, AVX2
; void OtsuHistogramRows(uint8_t* data, int width, int stride, int y0, int y1, uint32_t* out)
; void OtsuThresholdRows(uint8_t* data, int width, int stride, int y0, int y1, int t)
; Args: RCX=data, EDX=width, R8D=stride, R9D=y0, [stos]=y1, [stos]=out/t

.const
ALIGN 16
shufIn  db 0,1,2,80h, 3,4,5,80h, 6,7,8,80h, 9,10,11,80h
        db 0,1,2,80h, 3,4,5,80h, 6,7,8,80h, 9,10,11,80h
shufOut db 0,0,0, 4,4,4, 8,8,8, 12,12,12, 80h,80h,80h,80h
        db 0,0,0, 4,4,4, 8,8,8, 12,12,12, 80h,80h,80h,80h
maskG   dd 8 dup(000000FFh)

PUBLIC OtsuHistogramRows
PUBLIC OtsuThresholdRows

.code

; ------------------------------------------------------------
OtsuHistogramRows PROC FRAME
    push rsi
    .PUSHREG rsi
    push rdi
    .PUSHREG rdi
    push rbx
    .PUSHREG rbx
    sub rsp, 1056                     ; [rsp+0..1023] histogram, [rsp+1024..1055] bufor
    .ALLOCSTACK 1056
    .ENDPROLOG

    mov r10d, dword ptr [rsp+1120]    ; y1 (5. argument)
    movsxd r8, r8d                    ; stride jako 64 bity
    movsxd rax, r9d
    imul rax, r8
    lea rsi, [rcx+rax]                ; wskaznik na wiersz y0

    vpxor ymm0, ymm0, ymm0            ; zerowanie histogramu
    xor eax, eax
hi_zero:
    vmovdqu ymmword ptr [rsp+rax], ymm0
    add eax, 32
    cmp eax, 1024
    jl hi_zero

    mov eax, 00FF00FFh                ; maska B i R
    vmovd xmm4, eax
    vpbroadcastd ymm4, xmm4
    mov eax, 004D001Dh                ; wagi: 29 (B), 77 (R)
    vmovd xmm3, eax
    vpbroadcastd ymm3, xmm3
    mov eax, 96h                      ; waga: 150 (G)
    vmovd xmm2, eax
    vpbroadcastd ymm2, xmm2

hi_row:
    cmp r9d, r10d
    jge hi_done
    mov rdi, rsi                      ; biezacy piksel
    mov ebx, edx                      ; pozostale piksele w wierszu
hi_vec:
    cmp ebx, 10                       ; 8 pikseli + zapas na odczyt 28 bajtow
    jl hi_tail
    vmovdqu xmm0, xmmword ptr [rdi]
    vinserti128 ymm0, ymm0, xmmword ptr [rdi+12], 1
    vpshufb ymm0, ymm0, ymmword ptr [shufIn]   ; 8 pikseli jako dword B,G,R,0
    vpand ymm1, ymm0, ymm4
    vpmaddwd ymm1, ymm1, ymm3                  ; 29*B + 77*R
    vpsrld ymm0, ymm0, 8
    vpand ymm0, ymm0, ymmword ptr [maskG]
    vpmaddwd ymm0, ymm0, ymm2                  ; 150*G
    vpaddd ymm0, ymm0, ymm1
    vpsrld ymm0, ymm0, 8                       ; 8 wartosci szarosci

    vmovdqu ymmword ptr [rsp+1024], ymm0
    mov eax, dword ptr [rsp+1024]
    mov ecx, dword ptr [rsp+1028]
    inc dword ptr [rsp+rax*4]
    inc dword ptr [rsp+rcx*4]
    mov eax, dword ptr [rsp+1032]
    mov ecx, dword ptr [rsp+1036]
    inc dword ptr [rsp+rax*4]
    inc dword ptr [rsp+rcx*4]
    mov eax, dword ptr [rsp+1040]
    mov ecx, dword ptr [rsp+1044]
    inc dword ptr [rsp+rax*4]
    inc dword ptr [rsp+rcx*4]
    mov eax, dword ptr [rsp+1048]
    mov ecx, dword ptr [rsp+1052]
    inc dword ptr [rsp+rax*4]
    inc dword ptr [rsp+rcx*4]

    add rdi, 24
    sub ebx, 8
    jmp hi_vec
hi_tail:
    test ebx, ebx
    jle hi_next
hi_tail_loop:
    movzx eax, byte ptr [rdi]
    imul eax, eax, 29
    movzx ecx, byte ptr [rdi+1]
    imul ecx, ecx, 150
    add eax, ecx
    movzx ecx, byte ptr [rdi+2]
    imul ecx, ecx, 77
    add eax, ecx
    shr eax, 8
    inc dword ptr [rsp+rax*4]
    add rdi, 3
    dec ebx
    jnz hi_tail_loop
hi_next:
    add rsi, r8
    inc r9d
    jmp hi_row
hi_done:
    mov rdx, qword ptr [rsp+1128]     ; out (6. argument)
    xor eax, eax
hi_copy:
    vmovdqu ymm0, ymmword ptr [rsp+rax]
    vmovdqu ymmword ptr [rdx+rax], ymm0
    add eax, 32
    cmp eax, 1024
    jl hi_copy
    vzeroupper
    add rsp, 1056
    pop rbx
    pop rdi
    pop rsi
    ret
OtsuHistogramRows ENDP

; ------------------------------------------------------------
OtsuThresholdRows PROC FRAME
    push rsi
    .PUSHREG rsi
    push rdi
    .PUSHREG rdi
    push rbx
    .PUSHREG rbx
    .ENDPROLOG

    mov r10d, dword ptr [rsp+64]      ; y1
    mov r11d, dword ptr [rsp+72]      ; prog t
    movsxd r8, r8d
    movsxd rax, r9d
    imul rax, r8
    lea rsi, [rcx+rax]

    vmovd xmm5, r11d
    vpbroadcastd ymm5, xmm5           ; prog w kazdym dword
    mov eax, 00FF00FFh
    vmovd xmm4, eax
    vpbroadcastd ymm4, xmm4
    mov eax, 004D001Dh
    vmovd xmm3, eax
    vpbroadcastd ymm3, xmm3
    mov eax, 96h
    vmovd xmm2, eax
    vpbroadcastd ymm2, xmm2

th_row:
    cmp r9d, r10d
    jge th_done
    mov rdi, rsi
    mov ebx, edx
th_vec:
    cmp ebx, 10
    jl th_tail
    vmovdqu xmm0, xmmword ptr [rdi]
    vinserti128 ymm0, ymm0, xmmword ptr [rdi+12], 1
    vpshufb ymm0, ymm0, ymmword ptr [shufIn]
    vpand ymm1, ymm0, ymm4
    vpmaddwd ymm1, ymm1, ymm3
    vpsrld ymm0, ymm0, 8
    vpand ymm0, ymm0, ymmword ptr [maskG]
    vpmaddwd ymm0, ymm0, ymm2
    vpaddd ymm0, ymm0, ymm1
    vpsrld ymm0, ymm0, 8              ; szarosc
    vpcmpgtd ymm0, ymm0, ymm5         ; szarosc > prog -> 0xFFFFFFFF, inaczej 0
    vpshufb ymm0, ymm0, ymmword ptr [shufOut]  ; z powrotem do 3 bajtow na piksel
    vmovq qword ptr [rdi], xmm0
    vpextrd dword ptr [rdi+8], xmm0, 2
    vextracti128 xmm1, ymm0, 1
    vmovq qword ptr [rdi+12], xmm1
    vpextrd dword ptr [rdi+20], xmm1, 2
    add rdi, 24
    sub ebx, 8
    jmp th_vec
th_tail:
    test ebx, ebx
    jle th_next
th_tail_loop:
    movzx eax, byte ptr [rdi]
    imul eax, eax, 29
    movzx ecx, byte ptr [rdi+1]
    imul ecx, ecx, 150
    add eax, ecx
    movzx ecx, byte ptr [rdi+2]
    imul ecx, ecx, 77
    add eax, ecx
    shr eax, 8
    xor ecx, ecx
    cmp eax, r11d
    seta cl
    neg cl                            ; 1 -> 255, 0 -> 0
    mov byte ptr [rdi], cl
    mov byte ptr [rdi+1], cl
    mov byte ptr [rdi+2], cl
    add rdi, 3
    dec ebx
    jnz th_tail_loop
th_next:
    add rsi, r8
    inc r9d
    jmp th_row
th_done:
    vzeroupper
    pop rbx
    pop rdi
    pop rsi
    ret
OtsuThresholdRows ENDP

END