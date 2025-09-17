; kernel.asm — Snake em modo texto (80x25, BIOS int 10h/16h) com input responsivo
; Controles: W A S D ; ESC sai
; Compilar: nasm -f bin kernel.asm -o kernel.bin

BITS 16
ORG 0x8000

%define SCREEN_W     80
%define SCREEN_H     25
%define PLAY_MIN_X   1
%define PLAY_MIN_Y   1
%define PLAY_MAX_X   78
%define PLAY_MAX_Y   23
%define MAX_SEG      200

; dir: 0=cima, 1=dir, 2=baixo, 3=esq

start:
    ; modo texto 80x25
    mov ax, 0x0003
    int 0x10
    call cls

    call draw_border
    call draw_hud

    mov word [length], 5
    mov word [score], 0
    mov byte [grow], 0
    mov byte [dir], 1        ; direita
    mov word [head], 4       ; cabeça no índice 4 (0..4 usados)

    ; Cobra centralizada indo p/ direita: x=40..44, y=12
    mov si, 0
.init_loop:
    cmp si, word [length]
    jae .done_init
    mov ax, 40
    add ax, si
    mov dl, al
    mov dh, 12
    call set_body_xy
    inc si
    jmp .init_loop
.done_init:

    call draw_full_snake
    call place_food

main_loop:
    ; ====== nova cadência: primeiro esperamos um pouco, MAS lendo teclado todo instante ======
    call compute_delay           ; calcula [cur_delay] com base no score
    mov dx, [cur_delay]
    call wait_with_input         ; checa teclas durante a espera (ESC sai, direção muda na hora)

    ; ====== depois movemos a cobra e desenhamos ======
    call compute_next_head
    call collide_wall
    cmp al, 1
    je  game_over
    call collide_body
    cmp al, 1
    je  game_over

    call advance_snake
    call draw_step

    call check_eat
    jmp main_loop

game_over:
    call msg_game_over
halt:
    cli
    hlt
    jmp halt

; ==============================
; Funções de jogo
; ==============================

; compute_next_head -> coloca nx,ny com base em dir e cabeça atual
compute_next_head:
    push ax
    push si
    mov si, [head]
    call get_body_xy       ; DL=x, DH=y da cabeça atual
    mov al, [dir]
    cmp al, 0
    jne .chk_right
    dec dh                 ; up
    jmp .store
.chk_right:
    cmp al, 1
    jne .chk_down
    inc dl                 ; right
    jmp .store
.chk_down:
    cmp al, 2
    jne .left
    inc dh                 ; down
    jmp .store
.left:
    dec dl                 ; left
.store:
    mov [nx], dl
    mov [ny], dh
    pop si
    pop ax
    ret

; collide_wall -> AL=1 se bateu na parede
collide_wall:
    mov al, 0
    mov dl, [nx]
    mov dh, [ny]
    cmp dl, PLAY_MIN_X
    jb  .hit
    cmp dl, PLAY_MAX_X
    ja  .hit
    cmp dh, PLAY_MIN_Y
    jb  .hit
    cmp dh, PLAY_MAX_Y
    ja  .hit
    ret
.hit:
    mov al, 1
    ret

; collide_body -> AL=1 se (nx,ny) coincide com qualquer segmento
collide_body:
    push bx
    push si
    push dx
    mov al, 0
    mov bl, [nx]
    mov bh, [ny]
    mov cx, [length]
    mov si, [head]
.body_loop:
    cmp cx, 0
    je  .done
    cmp si, 0
    jne .ok
    mov si, MAX_SEG
.ok:
    dec si
    call get_body_xy_idx   ; DL, DH
    cmp dl, bl
    jne .next
    cmp dh, bh
    jne .next
    mov al, 1
    jmp .done
.next:
    dec cx
    jmp .body_loop
.done:
    pop dx
    pop si
    pop bx
    ret

; check_eat -> AL=1 se comeu; atualiza grow/score, HUD e já coloca nova fruta
check_eat:
    mov al, 0
    mov dl, [nx]
    mov dh, [ny]
    cmp dl, [food_x]
    jne .no
    cmp dh, [food_y]
    jne .no
    ; comeu!
    mov al, 1
    ; crescer +3
    mov bl, [grow]
    add bl, 3
    mov [grow], bl
    ; score += 10
    mov ax, [score]
    add ax, 10
    mov [score], ax
    ; atualiza HUD imediatamente
    call draw_hud
    ; e já gera nova fruta
    call place_food
    ret
.no:
    ret

; advance_snake:
;   - adiciona (nx,ny) como nova cabeça
;   - se grow>0: dec grow, length++
;   - senão: calcula tail_idx e apaga cauda no draw_step
advance_snake:
    push ax
    push bx
    push si
    ; head = (head + 1) % MAX_SEG
    mov ax, [head]
    inc ax
    cmp ax, MAX_SEG
    jb  .okh
    xor ax, ax
.okh:
    mov [head], ax
    mov si, ax
    mov dl, [nx]
    mov dh, [ny]
    call set_body_xy

    mov bl, [grow]
    cmp bl, 0
    je  .no_grow
    dec bl
    mov [grow], bl
    mov ax, [length]
    cmp ax, MAX_SEG
    jae .mark_none
    inc ax
    mov [length], ax
.mark_none:
    mov word [tail_idx], 0xFFFF
    jmp .done
.no_grow:
    ; tail = (head - length) mod MAX_SEG
    mov bx, [length]
    mov ax, [head]
    cmp ax, bx
    jae .sub_ok
    add ax, MAX_SEG
.sub_ok:
    sub ax, bx
    mov [tail_idx], ax
.done:
    pop si
    pop bx
    pop ax
    ret

; draw_step:
;   - head-1 -> 'o'
;   - nova cabeça (nx,ny) -> 'O'
;   - apaga cauda se tail_idx != 0xFFFF
draw_step:
    push ax
    push si
    ; corpo (head-1)
    mov ax, [head]
    cmp ax, 0
    jne .okp
    mov ax, MAX_SEG
.okp:
    dec ax
    mov si, ax
    call get_body_xy_idx
    mov al, 'o'
    call put_char_at_xy

    ; cabeça
    mov dl, [nx]
    mov dh, [ny]
    mov al, 'O'
    call put_char_at_xy

    ; cauda
    mov ax, [tail_idx]
    cmp ax, 0xFFFF
    je  .skip_tail
    mov si, ax
    call get_body_xy_idx
    mov al, ' '
    call put_char_at_xy
.skip_tail:
    pop si
    pop ax
    ret

; desenha tudo (inicial)
draw_full_snake:
    push cx
    push si
    call clear_playfield
    mov cx, [length]
    mov si, [head]
.redraw_loop:
    cmp cx, 0
    je  .done
    ; idx = (head - (cx-1)) mod MAX
    mov ax, [head]
    mov dx, cx
    dec dx
    cmp ax, dx
    jae .ok_idx
    add ax, MAX_SEG
.ok_idx:
    sub ax, dx
    mov si, ax
    call get_body_xy_idx
    cmp cx, 1
    jne .draw_body
    mov al, 'O'
    call put_char_at_xy
    jmp .cont
.draw_body:
    mov al, 'o'
    call put_char_at_xy
.cont:
    dec cx
    jmp .redraw_loop
.done:
    pop si
    pop cx
    ret

; rand16: gera pseudo-aleatório 16-bit em AX (LCG simples + tick do BIOS na 1ª vez)
rand_seed dw 0
rand16:
    push dx
    push bx
    mov ax, [rand_seed]
    cmp ax, 0
    jne .lcg
    ; semente inicial do tick BIOS
    push ds
    xor ax, ax
    mov ds, ax
    mov ax, [0x046C]
    pop ds
    add ax, 37
.lcg:
    ; LCG: seed = seed * 25173 + 13849
    mov bx, 25173
    mul bx           ; DX:AX = AX * BX
    add ax, 13849
    adc dx, 0
    ; mistura com deslocamento
    xor ax, dx
    mov [rand_seed], ax
    pop bx
    pop dx
    ret

; place_food: escolhe posicao aleatoria livre e desenha '*'
place_food:
    push ax
    push bx
    push cx
    push dx
.try:
    ; gera X
    call rand16            ; AX aleatório
    mov bl, (PLAY_MAX_X - PLAY_MIN_X + 1)   ; 78
    mov ah, 0
    div bl                 ; AL/BL -> AL=quo, AH=resto
    mov dl, ah             ; resto 0..(range-1)
    add dl, PLAY_MIN_X
    mov [food_x], dl

    ; gera Y (nova amostra)
    call rand16
    mov bl, (PLAY_MAX_Y - PLAY_MIN_Y + 1)   ; 23
    mov ah, 0
    div bl                 ; resto em AH
    mov dh, ah
    add dh, PLAY_MIN_Y
    mov [food_y], dh

    ; evitar sobrepor corpo
    call point_on_body
    cmp al, 1
    je .try

    ; desenha '*'
    mov dl, [food_x]
    mov dh, [food_y]
    mov al, '*'
    call put_char_at_xy

    pop dx
    pop cx
    pop bx
    pop ax
    ret


; point_on_body: AL=1 se (food_x,food_y) é um segmento
point_on_body:
    push bx
    push si
    push dx
    mov al, 0
    mov bl, [food_x]
    mov bh, [food_y]
    mov cx, [length]
    mov si, [head]
.chk:
    cmp cx, 0
    je  .done
    cmp si, 0
    jne .ok
    mov si, MAX_SEG
.ok:
    dec si
    call get_body_xy_idx
    cmp dl, bl
    jne .next
    cmp dh, bh
    jne .next
    mov al, 1
    jmp .done
.next:
    dec cx
    jmp .chk
.done:
    pop dx
    pop si
    pop bx
    ret

; ==============================
; Desenho/HUD/utilitários
; ==============================

draw_border:
    ; horizontais
    mov dh, 0
    mov dl, 0
.h_top:
    mov al, '#'
    call put_char_at_xy
    inc dl
    cmp dl, SCREEN_W
    jb  .h_top
    mov dh, SCREEN_H-1
    mov dl, 0
.h_bot:
    mov al, '#'
    call put_char_at_xy
    inc dl
    cmp dl, SCREEN_W
    jb  .h_bot
    ; verticais
    mov dl, 0
    mov dh, 1
.v_left:
    mov al, '#'
    call put_char_at_xy
    inc dh
    cmp dh, SCREEN_H-1
    jb  .v_left
    mov dl, SCREEN_W-1
    mov dh, 1
.v_right:
    mov al, '#'
    call put_char_at_xy
    inc dh
    cmp dh, SCREEN_H-1
    jb  .v_right
    ret

clear_playfield:
    push dx
    push cx
    mov dh, PLAY_MIN_Y
.row:
    mov dl, PLAY_MIN_X
.col:
    mov al, ' '
    call put_char_at_xy
    inc dl
    cmp dl, PLAY_MAX_X+1
    jb  .col
    inc dh
    cmp dh, PLAY_MAX_Y+1
    jb  .row
    pop cx
    pop dx
    ret

draw_hud:
    ; limpa linha 0
    mov dh, 0
    mov dl, 0
    mov cx, SCREEN_W
.hclr:
    mov al, ' '
    call put_char_at_xy
    inc dl
    loop .hclr

    mov dh, 0
    mov dl, 2
    mov si, msg_title
    call put_str_at

    mov dh, 0
    mov dl, 20
    mov si, msg_score
    call put_str_at

    mov dh, 0
    mov dl, 28
    mov ax, [score]
    call put_uint_at

    mov dh, 0
    mov dl, 45
    mov si, msg_esc
    call put_str_at
    ret

msg_game_over:
    call cls
    mov dh, 10
    mov dl, 28
    mov si, msg_over
    call put_str_at
    mov dh, 12
    mov dl, 24
    mov si, msg_final
    call put_str_at
    mov dh, 14
    mov dl, 37
    mov ax, [score]
    call put_uint_at
    ret

cls:
    mov ax, 0x0600
    mov bh, 0x07
    mov cx, 0
    mov dx, (24 << 8) | 79
    int 0x10
    ret

; posiciona (DL, DH) e imprime AL
put_char_at_xy:
    push ax
    push bx
    push dx
    mov ah, 0x02
    mov bh, 0
    int 0x10
    pop dx
    pop bx
    mov ah, 0x0E
    int 0x10
    pop ax
    ret

; imprime string (SI) em (DL, DH), avançando coluna
put_str_at:
    push ax
.next:
    lodsb
    or  al, al
    jz  .done
    call put_char_at_xy
    inc dl
    jmp .next
.done:
    pop ax
    ret

; imprime AX (unsigned) em (DL, DH), avançando coluna
put_uint_at:
    push ax
    push bx
    push cx
    push dx
    mov [cur_x], dl
    mov [cur_y], dh

    mov bx, 10
    xor cx, cx
    cmp ax, 0
    jne .conv
    mov al, '0'
    mov dl, [cur_x]
    mov dh, [cur_y]
    call put_char_at_xy
    inc byte [cur_x]
    jmp .done
.conv:
.loop:
    xor dx, dx
    div bx
    push dx
    inc cx
    cmp ax, 0
    jne .loop
.out:
    pop dx
    mov al, dl
    add al, '0'
    mov dl, [cur_x]
    mov dh, [cur_y]
    call put_char_at_xy
    inc byte [cur_x]
    loop .out
.done:
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ======== NOVO: cálculo de delay dinâmico =========
; cur_delay = max(delay_min, delay_base - (score/30)*delay_step)
compute_delay:
    push ax
    push bx
    push cx
    push dx

    mov ax, [delay_base]
    mov [cur_delay], ax

    mov bx, 30
    mov ax, [score]
    xor dx, dx
    div bx                 ; AX = score / 30
    cmp ax, 0
    je  .store

    mov cx, ax             ; cx = qtd de passos de redução
.reduce_loop:
    mov ax, [cur_delay]
    cmp ax, [delay_min]
    jbe .store
    sub ax, [delay_step]
    mov [cur_delay], ax
    loop .reduce_loop

.store:
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ======== NOVO: espera ativa com leitura de teclado =========
; Entrada: DX = contador de iterações
; Durante a espera, lê teclas e atualiza [dir] imediatamente; ESC -> game_over
wait_with_input:
    push ax
    push bx
.wloop:
    mov ah, 1
    int 0x16
    jz  .no_key
    mov ah, 0
    int 0x16
    cmp al, 27
    je  game_over
    ; normaliza para minúscula se A..Z
    cmp al, 'A'
    jb  .ck
    cmp al, 'Z'
    ja  .ck
    add al, 32
.ck:
    mov bl, [dir]
    cmp al, 'w'
    jne .cs
    cmp bl, 2
    je  .no_key
    mov byte [dir], 0
    jmp .no_key
.cs:
    cmp al, 's'
    jne .ca
    cmp bl, 0
    je  .no_key
    mov byte [dir], 2
    jmp .no_key
.ca:
    cmp al, 'a'
    jne .cd
    cmp bl, 1
    je  .no_key
    mov byte [dir], 3
    jmp .no_key
.cd:
    cmp al, 'd'
    jne .no_key
    cmp bl, 3
    je  .no_key
    mov byte [dir], 1
.no_key:
    dec dx
    jnz .wloop
    pop bx
    pop ax
    ret

; ==============================
; Buffer / acesso corpo
; ==============================

; set_body_xy: SI=index ; DL=x ; DH=y
set_body_xy:
    push di
    mov di, si
    mov [body_x + di], dl
    mov [body_y + di], dh
    pop di
    ret

; get_body_xy: SI=index atual ; DL, DH retornam coordenadas
get_body_xy:
    push di
    mov di, si
    mov dl, [body_x + di]
    mov dh, [body_y + di]
    pop di
    ret

; get_body_xy_idx: SI=index arbitrário
get_body_xy_idx:
    push di
    mov di, si
    mov dl, [body_x + di]
    mov dh, [body_y + di]
    pop di
    ret

; ==============================
; Dados
; ==============================

head      dw 0
length    dw 0
dir       db 0
score     dw 0
grow      db 0

nx        db 0
ny        db 0
tail_idx  dw 0xFFFF

food_x    db 0
food_y    db 0

cur_x     db 0
cur_y     db 0

; parâmetros de velocidade (ajuste aqui)
delay_base dw 10000   ; atraso inicial (menor = mais rápido)
delay_min  dw 3000    ; piso de atraso
delay_step dw 1000     ; quanto diminui por “nível”
cur_delay  dw 10000   ; calculado a cada frame

body_x    TIMES MAX_SEG db 0
body_y    TIMES MAX_SEG db 0

msg_title db 'SNAKE',0
msg_score db 'Score:',0
msg_esc   db 'ESC: sair',0
msg_over  db '--- GAME OVER ---',0
msg_final db 'Pontuacao final:',0
