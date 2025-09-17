; boot.asm  (NASM, formato binário)
; Bootloader 16-bit: carrega o segundo estágio (kernel.bin) e salta para ele.
; Montar: nasm -f bin boot.asm -o boot.bin

BITS 16
ORG 0x7C00

%define KERNEL_LOAD_SEG 0x0000
%define KERNEL_LOAD_OFF 0x8000
%define KERNEL_SECTORS  20       ; quantos setores (512B) ler após o boot

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00               ; pilha simples abaixo do boot
    sti

    ; guardar drive (passado pelo BIOS em DL)
    mov [boot_drive], dl

    ; limpar tela (modo texto 80x25)
    mov ax, 0x0003
    int 0x10

    ; mensagem
    mov si, msg_boot
.print:
    lodsb
    or  al, al
    jz  .load
    mov ah, 0x0E
    mov bh, 0x00
    mov bl, 0x07
    int 0x10
    jmp .print

.load:
    ; configurar para ler a partir do setor 2 (CL=2), trilha 0, cabeça 0
    mov ax, KERNEL_LOAD_SEG
    mov es, ax
    mov bx, KERNEL_LOAD_OFF

    mov ah, 0x02                  ; INT 13h - Read Sectors
    mov al, KERNEL_SECTORS        ; quantos setores
    mov ch, 0x00                  ; cilindro 0
    mov cl, 0x02                  ; setor inicial 2 (setor 1 = boot)
    mov dh, 0x00                  ; cabeça 0
    mov dl, [boot_drive]          ; drive
    int 0x13
    jc  disk_error

    ; salto para o kernel (0000:8000)
    jmp KERNEL_LOAD_SEG:KERNEL_LOAD_OFF

disk_error:
    mov si, msg_err
.err_print:
    lodsb
    or  al, al
    jz  .halt
    mov ah, 0x0E
    mov bh, 0x00
    mov bl, 0x0C
    int 0x10
    jmp .err_print
.halt:
    cli
    hlt
    jmp .halt

msg_boot db 'Booting microkernel...',0
msg_err  db 'Disk read error',0

boot_drive db 0

times 510-($-$$) db 0
dw 0xAA55
