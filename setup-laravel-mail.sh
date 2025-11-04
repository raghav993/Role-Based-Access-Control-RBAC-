#!/bin/bash
# ---------------------------------------------------------
# Laravel Email Setup Script (Clean Namespace + Queue Support)
# Author: Senior Laravel Developer
# ---------------------------------------------------------
for key in MAIL_MAILER MAIL_HOST MAIL_PORT MAIL_USERNAME MAIL_PASSWORD MAIL_ENCRYPTION MAIL_FROM_ADDRESS MAIL_FROM_NAME
do
  sed -i "/^${key}/d" .env
done

cat <<EOL >> .env

MAIL_MAILER=smtp
MAIL_HOST=smtp.gmail.com
MAIL_PORT=587
MAIL_USERNAME=kalim8669993@gmail.com
MAIL_PASSWORD=cuplkfympimuptkj
MAIL_FROM_ADDRESS=kalim8669993@gmail.com
MAIL_ENCRYPTION=tls
MAIL_FROM_NAME="\${APP_NAME}"

EOL

# --- 3. Ensure queue setup exists ---
php artisan queue:table > /dev/null 2>&1
php artisan migrate > /dev/null 2>&1

# --- 4. Create WelcomeMail class ---
php artisan make:mail WelcomeMail --markdown=emails.welcome > /dev/null 2>&1

MAIL_FILE="app/Mail/WelcomeMail.php"
if [ -f "$MAIL_FILE" ]; then
  cat <<'PHP' > $MAIL_FILE
<?php

namespace App\Mail;

use Illuminate\Bus\Queueable;
use Illuminate\Mail\Mailable;
use Illuminate\Queue\SerializesModels;
use Illuminate\Contracts\Queue\ShouldQueue;

class WelcomeMail extends Mailable implements ShouldQueue
{
    use Queueable, SerializesModels;

    public $user;

    public function __construct($user)
    {
        $this->user = $user;
    }

    public function build()
    {
        return $this->subject('Welcome to ' . config('app.name') . '!')
                    ->markdown('emails.welcome');
    }
}
PHP
fi

# --- 5. Create Markdown Template ---
mkdir -p resources/views/emails

cat <<'BLADE' > resources/views/emails/welcome.blade.php
@component('mail::message')
# Welcome, {{ $user->name ?? 'User' }}! 

We’re thrilled to have you join **{{ config('app.name') }}**.

@component('mail::button', ['url' => url('/')])
Go to Dashboard
@endcomponent

Thanks,<br>
{{ config('app.name') }}
@endcomponent
BLADE

# --- 6. Inject route safely with namespaces ---
ROUTE_FILE="routes/web.php"

# Add namespaces if not already present
grep -qxF "use Illuminate\Support\Facades\Route;" $ROUTE_FILE || echo "use Illuminate\Support\Facades\Route;" >> $ROUTE_FILE
grep -qxF "use Illuminate\Support\Facades\Mail;" $ROUTE_FILE || echo "use Illuminate\Support\Facades\Mail;" >> $ROUTE_FILE
grep -qxF "use App\Mail\WelcomeMail;" $ROUTE_FILE || echo "use App\Mail\WelcomeMail;" >> $ROUTE_FILE
grep -qxF "use App\Models\User;" $ROUTE_FILE || echo "use App\Models\User;" >> $ROUTE_FILE

# Add test route only if not exists
if ! grep -q "Route::get('/test-mail'" $ROUTE_FILE; then
cat <<'PHP' >> $ROUTE_FILE

Route::get('/test-mail', function () {
    $user = (object)['name' => 'Test User', 'email' => config('mail.from.address')];
    Mail::to($user->email)->queue(new WelcomeMail($user));
    return " Queued welcome email for " . $user->email;
});
PHP
else
  echo ""
fi

echo "Email system setup complete!"
