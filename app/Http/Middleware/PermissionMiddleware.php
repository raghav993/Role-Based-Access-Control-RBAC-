<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;

class PermissionMiddleware
{
    public function handle(Request $request, Closure $next, $permission)
    {
        $user = $request->user();
        if (! $user) {
            abort(403, 'Unauthorized');
        }

        if (! $user->hasPermission($permission)) {
            abort(403, 'Forbidden - permission required: ' . $permission);
        }

        return $next($request);
    }
}
