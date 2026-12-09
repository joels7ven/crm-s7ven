# Modelos de e-mail do Supabase Auth (Chat Closer)

Onde colar: Supabase → Authentication → Emails → Templates.

O link usa `token_hash` e abre a página `/definir-senha` do app. O código só é validado quando a pessoa clica em **Continuar**. Assim os robôs de segurança do Gmail e do Outlook, que abrem os links sozinhos, não gastam o convite.

Pré-requisito: **Site URL** do Supabase = endereço público do app (sem barra no fim).

## Invite user
Assunto: `Você foi convidado para o Chat Closer`
```html
<div style="font-family:Arial,sans-serif;max-width:520px;margin:0 auto;color:#142036">
  <h2 style="color:#101A2E">Chat Closer</h2>
  <p>Olá!</p>
  <p>Você foi convidado para acessar o <strong>Chat Closer</strong>, a central de atendimento da sua empresa.</p>
  <p>Clique no botão abaixo para criar sua senha e entrar:</p>
  <p style="margin:28px 0">
    <a href="{{ .SiteURL }}/definir-senha?token_hash={{ .TokenHash }}&type=invite" style="background:#4338CA;color:#ffffff;padding:12px 22px;border-radius:10px;text-decoration:none;font-weight:bold">Aceitar convite</a>
  </p>
  <p style="font-size:13px;color:#526078">O link vale por 24 horas. Se você não esperava este convite, ignore este e-mail.</p>
  <p style="font-size:13px;color:#526078">S7ven · Chat Closer</p>
</div>
```

## Reset password
Assunto: `Redefinir sua senha do Chat Closer`
```html
<div style="font-family:Arial,sans-serif;max-width:520px;margin:0 auto;color:#142036">
  <h2 style="color:#101A2E">Chat Closer</h2>
  <p>Recebemos um pedido para redefinir a sua senha.</p>
  <p style="margin:28px 0">
    <a href="{{ .SiteURL }}/definir-senha?token_hash={{ .TokenHash }}&type=recovery" style="background:#4338CA;color:#ffffff;padding:12px 22px;border-radius:10px;text-decoration:none;font-weight:bold">Criar nova senha</a>
  </p>
  <p style="font-size:13px;color:#526078">Se você não pediu, ignore este e-mail. Sua senha atual continua valendo.</p>
  <p style="font-size:13px;color:#526078">S7ven · Chat Closer</p>
</div>
```
