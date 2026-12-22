# RCSimBridge

**Vuela simuladores de drones y FPV en tu Mac con el control de DJI que ya tienes.**

RCSimBridge es una app pequeña de la barra de menú que convierte el control **DJI RC-N1** (el que viene con el Mini 2, Mini 3, Mini 3 Pro, Air 2/2S y Mavic 3) en un joystick USB que macOS reconoce. Así puedes practicar en **Uncrashed, Liftoff, VelociDrone, DRL Simulator, FPV SkyDive, TRYP FPV** y otros sin comprar otro radio.

[Read in English](README.md)

- **Sin drivers, sin Python y sin desactivar SIP.** Conectas el control, abres la app y vuelas.
- **Se ve como un radio FPV de verdad.** Aparece como un joystick HID estándar de 8 ejes, igual que un RadioMaster o TBS en modo joystick USB.
- **Latencia baja.** Pide una lectura nueva en cuanto llega la anterior y nunca acumula datos viejos.

> **Estado: versión temprana.** La descarga firmada espera a que Apple apruebe el permiso de dispositivo HID virtual. Mientras tanto puedes probar tu control con `rcsim monitor`.

## Cómo usarlo

1. Todavía no hay una descarga lista. Por ahora compila la app con `scripts/build-app.sh`, fírmala según [docs/SIGNING.md](docs/SIGNING.md) (sin el permiso no hay joystick) y arrastra `dist/RCSimBridge.app` a **Aplicaciones**.
2. Conecta el control a la Mac con un cable USB-C **de datos** por el puerto **de abajo** (entre los soportes de las palancas), no el de arriba que va al celular.
3. Enciende el control. No hace falta encender el dron.
4. Abre RCSimBridge. El ícono se rellena cuando detecta el control y las palancas se mueven en la vista previa.
5. En el simulador elige **RCSimBridge Joystick** como control y haz la calibración.

**Ojo con el acelerador:** la palanca de acelerador de DJI regresa al centro, y la de un radio FPV se queda donde la dejas. En simuladores FPV/acro, palanca al centro equivale a medio acelerador.

## Problemas comunes

| Qué pasa | Qué hacer |
|---|---|
| Se queda en "Looking for a DJI remote…" | Usa el puerto **de abajo** y un cable de datos (muchos cables solo cargan). Revisa que el control esté encendido. `rcsim list` debe mostrar una línea con `*`. |
| Abre el puerto pero el control no responde | Cierra DJI Assistant 2 y desconecta y vuelve a conectar el control. |
| "macOS refused to create the virtual joystick" | Es una copia compilada por ti sin firmar. Usa la versión de Releases o lee [docs/SIGNING.md](docs/SIGNING.md). |
| El simulador no ve el joystick | Reinicia el simulador después de que la app diga "joystick live". |

Requiere macOS 15 o más nuevo. Funciona en Apple silicon e Intel. Licencia MIT. No está afiliado a DJI.
