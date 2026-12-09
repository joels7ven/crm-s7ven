# Modelos de e-mail do Supabase Auth (Chat Closer)

Onde colar: Supabase → Authentication → Emails → Templates. Em cada modelo, troque o **Subject** e cole o conteúdo inteiro do arquivo `.html` no **Body**.

- O link usa `token_hash` e abre a página `/definir-senha` do app. O código só é validado quando a pessoa clica em **Continuar**, para que os robôs de segurança do Gmail e do Outlook não gastem o link.
- O convite e a redefinição mostram a **empresa** e o **papel** quando a função `enviar-convite` os informa (`{{ .Data.empresa }}`, `{{ .Data.papel_rotulo }}`).
- Pré-requisito: o **Site URL** do Supabase deve ser o endereço público do app, sem barra no fim.

| Modelo no Supabase | Assunto (Subject) | Arquivo |
|---|---|---|
| Invite user | `Você foi convidado para o Chat Closer` | `convite.html` |
| Reset password | `Crie ou redefina sua senha do Chat Closer` | `redefinir-senha.html` |
| Confirm signup | `Confirme seu e-mail no Chat Closer` | `confirmar-cadastro.html` |
| Magic link | `Seu link de acesso ao Chat Closer` | `link-de-acesso.html` |
| Change email address | `Confirme o novo e-mail no Chat Closer` | `trocar-email.html` |
| Reauthentication | `{{ .Token }} é seu código de verificação` | `reautenticacao.html` |
