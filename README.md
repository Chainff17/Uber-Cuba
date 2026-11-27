# Vamos Cuba

MVP web para solicitar viajes en La Habana y aceptarlos desde una cuenta de conductor. El proyecto **no está conectado** a ninguna base de datos: hay que configurar un proyecto Supabase propio antes de usar cuentas o solicitudes.

## Ponerlo en marcha

1. Crea o elige un proyecto Supabase dedicado a esta aplicación. En su editor SQL, ejecuta una sola vez el contenido de `supabase/migrations/20261127000000_vamos_mvp.sql` (o aplica la migración mediante la CLI de Supabase). La migración crea sus propias tablas, políticas y funciones. Instálala **antes** de registrar cuentas; las cuentas de Auth ya existentes no recibirán automáticamente un perfil de Vamos.
2. Activa el acceso por correo y contraseña en Supabase Auth. Si está activada la confirmación de correo, configura la URL del sitio y las URLs de redirección permitidas en Supabase y confirma el correo antes de iniciar sesión. Para pruebas, usa dos cuentas nuevas, una de pasajero y otra de conductor.
3. Copia `.env.example` a `.env.local` y coloca la URL del proyecto y su clave **publicable o anon**. La clave se expone en el navegador; **nunca** uses una clave `service_role` o secreta. El navegador de cada usuario debe poder acceder a la URL configurada.
4. Ejecuta:

```bash
npm install
npm run dev
```

Para compilar: `npm run build`. Reinicia el servidor después de cambiar variables de entorno.

## Cómo probar el flujo

- Registra una cuenta de pasajero y otra de conductor. El rol se elige al registrarse y no se puede cambiar desde la aplicación.
- Con la cuenta de pasajero, escribe direcciones, elige una categoría y confirma la solicitud. El pasajero puede consultar su estado y cancelar antes de que empiece.
- Con la cuenta de conductor, abre **Solicitudes**, acepta un viaje y después márcalo como iniciado y completado. Ambos participantes pueden cancelar antes del inicio. Las listas se actualizan cada cinco segundos.
- Tras aceptar, los participantes pueden ver el nombre y teléfono del otro para acordar el precio y la recogida. El pago es en efectivo fuera de la aplicación; no se calculan ni cobran tarifas.

Las políticas RLS limitan la lectura de viajes y perfiles. Las escrituras pasan por funciones SQL que comprueban el rol y las transiciones permitidas. La aceptación se hace con una actualización atómica y hay índices que limitan cada cuenta a un viaje activo. Los conductores ven las direcciones de las solicitudes pendientes; los datos de contacto solo se comparten con el otro participante durante un viaje aceptado o iniciado.

## Límites importantes

Esto es una base para un piloto, **no un servicio listo para operar en producción**. El mapa es ilustrativo y no indica rutas ni vehículos reales; las direcciones se introducen a mano. No hay GPS, cálculo de distancias o precios, emparejamiento por cercanía o categoría, agrupación de pasajeros, notificaciones, pagos digitales, verificación de conductores, soporte ni herramientas de seguridad. Cualquiera puede registrarse como conductor: hace falta un proceso de aprobación, verificaciones, controles antifraude y revisión legal y de seguridad antes de usarlo con usuarios reales. No se ha conectado ni modificado el proyecto Supabase existente del usuario.

## Publicación en GitHub Pages

El flujo `.github/workflows/pages.yml` compila y publica en GitHub Pages con la ruta base `/Uber-Cuba/`. En los ajustes del repositorio, selecciona **Settings → Pages → Build and deployment → Source: GitHub Actions**. El flujo se ejecuta al enviar cambios a `main` o a la rama de trabajo. Una vez que el flujo exista en la rama predeterminada, también podrá iniciarse manualmente desde Actions. Si el entorno `github-pages` restringe las ramas, autoriza la rama de trabajo o integra los cambios en `main` antes de publicar.

Para activar las cuentas y solicitudes en la versión publicada, añade las variables de repositorio `VITE_SUPABASE_URL` y `VITE_SUPABASE_ANON_KEY` en **Settings → Secrets and variables → Actions → Variables** y vuelve a ejecutar el flujo. Usa únicamente la clave publicable/anon; ambas variables son visibles en el código descargado por los navegadores. Configura además en Supabase Auth la URL publicada y sus redirecciones permitidas. Sin esas variables, la página abre mostrando que falta la conexión; no finge enviar viajes.
