<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;

class RoleMiddleware
{
    public function handle(Request $request, Closure $next, $role)
    {
        $user = $request->user();
        if (! $user) {
            abort(403, 'Unauthorized');
        }

        if (! $user->hasRole($role)) {
            abort(403, 'Forbidden - role required: ' . $role);
        }

        return $next($request);
    }
}
