# Microkernel com jogo Snake

Este projeto entrega um “micro kernel” mínimo que inicializa por um bootloader em Assembly, entra em modo texto 80×25 do BIOS e executa um kernel (também em Assembly) que:

* exibe caracteres em tela (int 10h);
* interage com interrupções da CPU para ler teclado (int 16h);
* roda um jogo interativo simples: **Snake** em modo texto, com borda, corpo, fruta, pontuação, colisões e velocidade dinâmica.

O ambiente proposto é **Windows** ou **Linux**, utilizando **NASM** para montar os binários e **QEMU** para executar a imagem como disquete (floppy) de 1,44 MB.

---

## 1) Requisitos

* **NASM** (montador)
* **QEMU** (emulador i386)
* Windows: Prompt de Comando + PowerShell
* Linux: shell com `dd`, `make` ou comandos básicos

---

## 2) Estrutura do projeto

```
.
├─ boot.asm          ; bootloader (512 bytes, com 0xAA55 no final)
├─ kernel.asm        ; “kernel” com o game Snake (modo texto)
├─ build.bat         ; script de build para Windows
├─ run.bat           ; script de run do build para Windows
└─ build\out\        ; (gerado) artefatos: boot.bin, kernel.bin, os.img, run.bat
```

---

## 3) Como compilar e executar

### 3.1 No Windows

1. Abra um **Terminal** na pasta do projeto.
2. Execute:

   ```
   build.bat
   ```

   Isso irá:

   * montar `boot.asm` -> `build\out\boot.bin`
   * montar `kernel.asm` -> `build\out\kernel.bin`
   * criar `build\out\os.img` de 1,44 MB (bootável)
   * criar `build\out\run.bat` para rodar no QEMU
3. Para executar:

   ```
   run.bat
   ```

---

### 3.2 No Linux

1. Monte os binários com NASM:

   ```bash
   nasm -f bin boot.asm -o boot.bin
   nasm -f bin kernel.asm -o kernel.bin
   ```

2. Crie uma imagem de disquete 1,44 MB:

   ```bash
   dd if=/dev/zero of=os.img bs=512 count=2880
   ```

3. Grave o bootloader e o kernel:

   ```bash
   dd if=boot.bin of=os.img conv=notrunc
   dd if=kernel.bin of=os.img bs=512 seek=1 conv=notrunc
   ```

4. Execute no QEMU:

   ```bash
   qemu-system-i386 -fda os.img -boot a -m 16
   ```


---

## 4) O que o kernel faz (visão técnica)

* Usa **int 10h** para vídeo: modo texto, cursor, impressão de caracteres.
* Usa **int 16h** para teclado: checagem e leitura de teclas.
* Implementa o **jogo Snake** em loop: calcula próximo frame, verifica colisões, move cobra, desenha, trata pontuação e frutas.
* Responsividade: teclado checado durante a espera do frame.
* Velocidade aumenta de acordo com o **score** (ver seção 6).

---

## 5) Controles do jogo

* `W` / `A` / `S` / `D` para mover a cobra.
* `ESC` encerra e mostra a pontuação final.

---

## 6) Velocidade e Nível

A cada 30 pontos o jogo aumenta de nível, diminuindo o delay entre frames.
O cálculo é:

```
nivel     = floor(score / 30)
cur_delay = max(delay_min, delay_base - nivel * delay_step)
```

* `delay_base` = atraso inicial
* `delay_step` = redução por nível
* `delay_min`  = limite mínimo de atraso

---

## 7) Critérios de qualidade (rubrica)

* **Exibir caracteres em tela**: implementado com int 10h.
* **Interagir com interrupções e ler teclado**: implementado com int 16h.
* **Jogo interativo**: Snake com borda, corpo, fruta, score dinâmico, colisões e aumento de velocidade.

---

## 8) Observações finais

* O `boot.asm` deve ter 512 bytes e terminar com a assinatura `0xAA55`.
* O `kernel.asm` pode crescer, desde que seja carregado corretamente a partir do setor 1.
* QEMU deve ser chamado com `-fda os.img -boot a` para simular disquete.
