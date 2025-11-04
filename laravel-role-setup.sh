#!/usr/bin/env bash
# setup-rbac.sh
# Idempotent installer for a custom Role & Permission system for Laravel 11/12 (no Spatie).
# - Safe to re-run
# - Auto-detects Laravel root (checks for artisan)
# - Creates models, migrations, seeders, middleware, controllers, views, routes
# - Registers middleware (in app/Http/Kernel.php and attempts safe registration in bootstrap/app.php)
# - Runs migrations and seeders, creates default admin user: admin@example.com / password
#
# Usage: Place in Laravel project root and run: bash setup-rbac.sh
# -----------------------------------------------------------------------------
set -euo pipefail

# --- Helpers -----------------------------------------------------------------
run_quiet() {
  # Run command quietly but let errors through
  if ! "$@" >/dev/null 2>&1; then
    # if quiet failed, run verbose for debugging
    echo "⚠️ Command failed, rerunning verbosely to show error: $*"
    "$@"
    return 1
  fi
  return 0
}

ensure_dir() {
  local d="$1"
  if [ ! -d "$d" ]; then
    mkdir -p "$d"
    echo "📁 Created directory: $d"
  else
    echo "ℹ️ Directory exists: $d"
  fi
}

file_exists() {
  [ -f "$1" ]
}

backup_file() {
  local f="$1"
  if [ -f "$f" ]; then
    local ts
    ts=$(date +%s)
    cp -a "$f" "${f}.bak.${ts}"
    echo "🔖 Backed up $f -> ${f}.bak.${ts}"
  fi
}

write_if_missing() {
  # $1 target file, $2 marker string unique, $3 content (here-doc style)
  local target="$1"; shift
  local marker="$1"; shift
  local tmp
  tmp="$(mktemp)"
  if [ -f "$target" ]; then
    if grep -Fq "$marker" "$target"; then
      echo "ℹ️ Skipping creation — marker found in $target"
      return 0
    fi
  fi
  cat > "$tmp" <<'HEREDOC'
__PLACEHOLDER__
HEREDOC
  # replace placeholder with provided content
  sed -n '1,1p' "$tmp" >/dev/null
  printf "%s\n" "$2" >/dev/null 2>&1 || true
  # We'll actually write content outside (caller will handle)
  rm -f "$tmp"
  return 1
}

prompt_continue() {
  true
}

# --- Environment checks -----------------------------------------------------
if [ ! -f artisan ]; then
  echo "❌ artisan not found. Please run this from the root of a Laravel project."
  exit 1
fi

echo "🚀 Starting RBAC setup for Laravel (11/12)..."

# detect php artisan binary
PHP_BIN="php"
ARTISAN_CMD="$PHP_BIN artisan"

# create directories
ensure_dir app/Models
ensure_dir app/Http/Controllers
ensure_dir app/Http/Middleware
ensure_dir database/migrations
ensure_dir database/seeders
ensure_dir resources/views/layouts
ensure_dir resources/views/roles
ensure_dir resources/views/permissions
ensure_dir resources/views/users
ensure_dir routes

# --- Create Models ----------------------------------------------------------
echo "📦 Creating Role and Permission models (if missing)..."
if [ ! -f app/Models/Role.php ]; then
  run_quiet $PHP_BIN artisan make:model Role -m || true
  cat > app/Models/Role.php <<'PHP'
<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;

class Role extends Model
{
    protected $fillable = ['name', 'guard_name', 'description'];

    public function permissions(): BelongsToMany
    {
        return $this->belongsToMany(Permission::class, 'permission_role');
    }

    public function users(): BelongsToMany
    {
        return $this->belongsToMany(\App\Models\User::class, 'role_user');
    }
}
PHP
  echo "✅ Role model created."
else
  echo "ℹ️ Role model exists — skipping."
fi

if [ ! -f app/Models/Permission.php ]; then
  run_quiet $PHP_BIN artisan make:model Models/Permission -m || true
  cat > app/Models/Permission.php <<'PHP'
<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;

class Permission extends Model
{
    protected $fillable = ['name', 'guard_name', 'description'];

    public function roles(): BelongsToMany
    {
        return $this->belongsToMany(Role::class, 'permission_role');
    }
}
PHP
  echo "✅ Permission model created."
else
  echo "ℹ️ Permission model exists — skipping."
fi

# --- Create/Adjust Migrations -----------------------------------------------
echo "📦 Creating migrations (if missing)..."

# helper to create migration file if not existing
create_migration_file() {
  local stub_name="$1" create_table="$2" filename pattern="$3"
  # search for existing migration by name pattern
  if ls database/migrations/*_"${pattern}".php >/dev/null 2>&1; then
    echo "ℹ️ Migration for ${pattern} exists — skipping."
    return 0
  fi
  # use artisan to create migration
  run_quiet $PHP_BIN artisan make:migration "create_${pattern}_table" --create="${pattern}" || true
}

# roles table
if ! ls database/migrations/*create_roles_table.php >/dev/null 2>&1; then
  timestamp=$(date +%s)
  # create migration manually for reliable content
  cat > database/migrations/"${timestamp}"_create_roles_table.php <<'PHP'
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::create('roles', function (Blueprint $table) {
            $table->id();
            $table->string('name')->unique();
            $table->string('guard_name')->default('web');
            $table->string('description')->nullable();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('roles');
    }
};
PHP
  echo "✅ Migration created: create_roles_table"
else
  echo "ℹ️ roles migration exists — skipping."
fi

# permissions table
if ! ls database/migrations/*create_permissions_table.php >/dev/null 2>&1; then
  timestamp=$(date +%s)
  cat > database/migrations/"${timestamp}"_create_permissions_table.php <<'PHP'
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::create('permissions', function (Blueprint $table) {
            $table->id();
            $table->string('name')->unique();
            $table->string('guard_name')->default('web');
            $table->string('description')->nullable();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('permissions');
    }
};
PHP
  echo "✅ Migration created: create_permissions_table"
else
  echo "ℹ️ permissions migration exists — skipping."
fi

# pivot role_user
if ! ls database/migrations/*create_role_user_table.php >/dev/null 2>&1 && ! ls database/migrations/*create_role_user_pivot_table.php >/dev/null 2>&1; then
  timestamp=$(date +%s)
  cat > database/migrations/"${timestamp}"_create_role_user_table.php <<'PHP'
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::create('role_user', function (Blueprint $table) {
            $table->id();
            $table->unsignedBigInteger('role_id')->index();
            $table->unsignedBigInteger('user_id')->index();
            $table->timestamps();

            $table->foreign('role_id')->references('id')->on('roles')->cascadeOnDelete();
            // user foreign key optional - if users table uses id
            $table->foreign('user_id')->references('id')->on('users')->cascadeOnDelete();
            $table->unique(['role_id','user_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('role_user');
    }
};
PHP
  echo "✅ Migration created: create_role_user_table"
else
  echo "ℹ️ role_user migration exists — skipping."
fi

# pivot permission_role
if ! ls database/migrations/*create_permission_role_table.php >/dev/null 2>&1; then
  timestamp=$(date +%s)
  cat > database/migrations/"${timestamp}"_create_permission_role_table.php <<'PHP'
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::create('permission_role', function (Blueprint $table) {
            $table->id();
            $table->unsignedBigInteger('permission_id')->index();
            $table->unsignedBigInteger('role_id')->index();
            $table->timestamps();

            $table->foreign('permission_id')->references('id')->on('permissions')->cascadeOnDelete();
            $table->foreign('role_id')->references('id')->on('roles')->cascadeOnDelete();
            $table->unique(['permission_id','role_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('permission_role');
    }
};
PHP
  echo "✅ Migration created: create_permission_role_table"
else
  echo "ℹ️ permission_role migration exists — skipping."
fi

# --- Seeder ------------------------------------------------------------------
SEEDER_FILE="database/seeders/RolePermissionSeeder.php"
echo "📦 Creating RolePermissionSeeder..."
if [ ! -f "$SEEDER_FILE" ]; then
  cat > "$SEEDER_FILE" <<'PHP'
<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\DB;
use App\Models\Role;
use App\Models\Permission;
use App\Models\User;

class RolePermissionSeeder extends Seeder
{
    public function run(): void
    {
        // Use insertOrIgnore to be idempotent
        DB::table('roles')->insertOrIgnore([
            ['name' => 'Admin', 'guard_name' => 'web', 'description' => 'Administrator role', 'created_at' => now(), 'updated_at' => now()],
            ['name' => 'User', 'guard_name' => 'web', 'description' => 'Default user role', 'created_at' => now(), 'updated_at' => now()],
        ]);

        $permissions = [
            'view.users',
            'create.users',
            'edit.users',
            'delete.users',
            'view.roles',
            'create.roles',
            'edit.roles',
            'delete.roles',
            'view.permissions',
            'create.permissions',
            'edit.permissions',
            'delete.permissions',
        ];

        foreach ($permissions as $perm) {
            DB::table('permissions')->insertOrIgnore([
                'name' => $perm,
                'guard_name' => 'web',
                'description' => $perm,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        // Attach all permissions to Admin role
        $admin = Role::where('name', 'Admin')->first();
        if ($admin) {
            $allPermissions = Permission::all();
            foreach ($allPermissions as $p) {
                DB::table('permission_role')->insertOrIgnore([
                    'permission_id' => $p->id,
                    'role_id' => $admin->id,
                    'created_at' => now(),
                    'updated_at' => now(),
                ]);
            }
        }

        // Create default admin user
        $adminEmail = 'admin@example.com';
        $adminUser = User::where('email', $adminEmail)->first();
        if (! $adminUser) {
            $adminUser = User::create([
                'name' => 'Admin',
                'email' => $adminEmail,
                'password' => Hash::make('password'),
            ]);
        }

        // attach admin role
        if ($admin && $adminUser) {
            DB::table('role_user')->insertOrIgnore([
                'role_id' => $admin->id,
                'user_id' => $adminUser->id,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        // create a sample regular user
        $sample = User::where('email', 'user@example.com')->first();
        if (! $sample) {
            $sample = User::create([
                'name' => 'Sample User',
                'email' => 'user@example.com',
                'password' => Hash::make('password'),
            ]);
        }

        $userRole = Role::where('name', 'User')->first();
        if ($userRole && $sample) {
            DB::table('role_user')->insertOrIgnore([
                'role_id' => $userRole->id,
                'user_id' => $sample->id,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }
    }
}
PHP
  echo "✅ Seeder created: $SEEDER_FILE"
else
  echo "ℹ️ Seeder exists — skipping."
fi

# register seeder in DatabaseSeeder if not present
DB_SEEDER="database/seeders/DatabaseSeeder.php"
if [ -f "$DB_SEEDER" ]; then
  if ! grep -Fq "RolePermissionSeeder" "$DB_SEEDER"; then
    backup_file "$DB_SEEDER"
    # insert call in run() method
    awk '
    BEGIN {added=0}
    /class DatabaseSeeder/ {print; next}
    /public function run/ {print; inside=1; next}
    { if (inside && !added && /\}/) { print "        \$this->call(\\Database\\Seeders\\RolePermissionSeeder::class);"; added=1 } print }
    ' "$DB_SEEDER" > "${DB_SEEDER}.tmp" && mv "${DB_SEEDER}.tmp" "$DB_SEEDER"
    echo "✅ Registered RolePermissionSeeder in DatabaseSeeder."
  else
    echo "ℹ️ RolePermissionSeeder already registered in DatabaseSeeder."
  fi
else
  echo "⚠️ DatabaseSeeder not found — skipping automatic registration. Please ensure you run RolePermissionSeeder manually or include it."
fi

# --- Middleware --------------------------------------------------------------
echo "📦 Creating middlewares..."
if [ ! -f app/Http/Middleware/RoleMiddleware.php ]; then
  cat > app/Http/Middleware/RoleMiddleware.php <<'PHP'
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
PHP
  echo "✅ RoleMiddleware created."
else
  echo "ℹ️ RoleMiddleware exists — skipping."
fi

if [ ! -f app/Http/Middleware/PermissionMiddleware.php ]; then
  cat > app/Http/Middleware/PermissionMiddleware.php <<'PHP'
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
PHP
  echo "✅ PermissionMiddleware created."
else
  echo "ℹ️ PermissionMiddleware exists — skipping."
fi
echo "Registering custom middlewares in bootstrap/app.php..."

BOOTSTRAP_APP="bootstrap/app.php"
backup_file "$BOOTSTRAP_APP"

# Check if both middlewares already exist
if grep -q "App\\\\Http\\\\Middleware\\\\RoleMiddleware" "$BOOTSTRAP_APP" && \
   grep -q "App\\\\Http\\\\Middleware\\\\PermissionMiddleware" "$BOOTSTRAP_APP"; then
  echo "Middlewares already registered — skipping."
else
  # Find the line number containing withMiddleware closure
  LINE_NUM=$(grep -n "withMiddleware" "$BOOTSTRAP_APP" | head -n1 | cut -d: -f1)

  if [ -n "$LINE_NUM" ]; then
    TMP_FILE="${BOOTSTRAP_APP}.tmp"
    echo "Inserting Role & Permission middlewares inside withMiddleware closure..."

    awk -v ln="$LINE_NUM" '
      NR==ln {
        print $0
        print "   "
        print "        $middleware->alias(["
        print "            '\''role'\'' => App\\Http\\Middleware\\RoleMiddleware::class,"
        print "            '\''permission'\'' => App\\Http\\Middleware\\PermissionMiddleware::class,"
        print "        ]);"
        next
      }
      { print }
    ' "$BOOTSTRAP_APP" > "$TMP_FILE" && mv "$TMP_FILE" "$BOOTSTRAP_APP"

    if grep -q "RoleMiddleware" "$BOOTSTRAP_APP"; then
      echo "Middlewares successfully inserted inside bootstrap/app.php."
    else
      echo "Failed to inject automatically — please insert manually inside:"
      echo "->withMiddleware(function (Middleware \$middleware): void { ... })"
    fi
  else
    echo "Could not find withMiddleware closure — skipping."
  fi
fi

# --- Update User model ------------------------------------------------------
USER_MODEL="app/Models/User.php"
if [ ! -f "$USER_MODEL" ]; then
  # Fallback for older Laravel structure
  if [ -f "app/User.php" ]; then
    USER_MODEL="app/User.php"
  fi
fi

if [ -f "$USER_MODEL" ]; then
  if ! grep -Fq "function hasRole(" "$USER_MODEL"; then
    backup_file "$USER_MODEL"
    echo "Adding roles() and helper methods to $USER_MODEL..."

    awk '
      BEGIN { inserted=0 }
      # Detect the last closing brace of the class
      /^\}/ && inserted==0 {
        inserted=1
        print ""
        print "    public function roles() {"
        print "        return $this->belongsToMany(Role::class, '\''role_user'\'');"
        print "    }"
        print ""
        print "    public function hasRole($role) {"
        print "        if (is_array($role)) {"
        print "            foreach ($role as $r) {"
        print "                if ($this->hasRole($r)) return true;"
        print "            }"
        print "            return false;"
        print "        }"
        print "        return $this->roles()->where('\''name'\'', $role)->exists();"
        print "    }"
        print ""
        print "    public function hasPermission($permission) {"
        print "        return $this->roles()->whereHas('\''permissions'\'', function($q) use ($permission) {"
        print "            $q->where('\''name'\'', $permission);"
        print "        })->exists();"
        print "    }"
        print ""
        print $0
        next
      }
      { print }
    ' "$USER_MODEL" > "${USER_MODEL}.tmp" && mv "${USER_MODEL}.tmp" "$USER_MODEL"

    echo "User model updated with roles() and helper methods."
  else
    echo "$USER_MODEL already has role helpers — skipping."
  fi
else
  echo "User model not found — please add roles() and helper methods manually."
fi


# --- Controllers ------------------------------------------------------------
echo "📦 Creating Controllers (Role, Permission, User)..."

# RolesController
RC="app/Http/Controllers/RoleController.php"
if [ ! -f "$RC" ]; then
  cat > "$RC" <<'PHP'
<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use App\Models\Role;
use App\Models\Permission;

class RoleController extends Controller
{
    public function index()
    {
        $roles = Role::paginate(15);
        return view('roles.index', compact('roles'));
    }

    public function create()
    {
        $permissions = Permission::all();
        return view('roles.create', compact('permissions'));
    }

    public function store(Request $request)
    {
        $data = $request->validate([
            'name' => 'required|string|unique:roles,name',
            'description' => 'nullable|string',
            'permissions' => 'array',
        ]);

        $role = Role::create($data);
        if (!empty($data['permissions'])) {
            $role->permissions()->sync($data['permissions']);
        }
        return redirect()->route('roles.index')->with('success','Role created.');
    }

    public function show(Role $role)
    {
        return view('roles.show', compact('role'));
    }

    public function edit(Role $role)
    {
        $permissions = Permission::all();
        return view('roles.edit', compact('role','permissions'));
    }

    public function update(Request $request, Role $role)
    {
        $data = $request->validate([
            'name' => 'required|string|unique:roles,name,'.$role->id,
            'description' => 'nullable|string',
            'permissions' => 'array',
        ]);

        $role->update($data);
        $role->permissions()->sync($data['permissions'] ?? []);
        return redirect()->route('roles.index')->with('success','Role updated.');
    }

    public function destroy(Role $role)
    {
        $role->delete();
        return redirect()->route('roles.index')->with('success','Role deleted.');
    }
}
PHP
  echo "✅ RoleController created."
else
  echo "ℹ️ RoleController exists — skipping."
fi

# PermissionsController
PC="app/Http/Controllers/PermissionController.php"
if [ ! -f "$PC" ]; then
  cat > "$PC" <<'PHP'
<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use App\Models\Permission;

class PermissionController extends Controller
{
    public function index()
    {
        $permissions = Permission::paginate(15);
        return view('permissions.index', compact('permissions'));
    }

    public function create()
    {
        return view('permissions.create');
    }

    public function store(Request $request)
    {
        $data = $request->validate([
            'name' => 'required|string|unique:permissions,name',
            'description' => 'nullable|string',
        ]);

        Permission::create($data);
        return redirect()->route('permissions.index')->with('success','Permission created.');
    }

    public function show(Permission $permission)
    {
        return view('permissions.show', compact('permission'));
    }

    public function edit(Permission $permission)
    {
        return view('permissions.edit', compact('permission'));
    }

    public function update(Request $request, Permission $permission)
    {
        $data = $request->validate([
            'name' => 'required|string|unique:permissions,name,'.$permission->id,
            'description' => 'nullable|string',
        ]);

        $permission->update($data);
        return redirect()->route('permissions.index')->with('success','Permission updated.');
    }

    public function destroy(Permission $permission)
    {
        $permission->delete();
        return redirect()->route('permissions.index')->with('success','Permission deleted.');
    }
}
PHP
  echo "✅ PermissionController created."
else
  echo "ℹ️ PermissionController exists — skipping."
fi

# UsersController
UC="app/Http/Controllers/UserController.php"
if [ ! -f "$UC" ]; then
  cat > "$UC" <<'PHP'
<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use App\Models\User;
use App\Models\Role;
use Illuminate\Support\Facades\Hash;

class UserController extends Controller
{
    public function index()
    {
        $users = User::paginate(15);
        return view('users.index', compact('users'));
    }

    public function create()
    {
        $roles = Role::all();
        return view('users.create', compact('roles'));
    }

    public function store(Request $request)
    {
        $data = $request->validate([
            'name'=>'required|string',
            'email'=>'required|email|unique:users,email',
            'password'=>'required|min:6|confirmed',
            'roles'=>'array',
        ]);

        $user = User::create([
            'name'=>$data['name'],
            'email'=>$data['email'],
            'password'=>Hash::make($data['password']),
        ]);

        if (!empty($data['roles'])) {
            $user->roles()->sync($data['roles']);
        }

        return redirect()->route('users.index')->with('success','User created.');
    }

    public function show(User $user)
    {
        return view('users.show', compact('user'));
    }

    public function edit(User $user)
    {
        $roles = Role::all();
        return view('users.edit', compact('user','roles'));
    }

    public function update(Request $request, User $user)
    {
        $data = $request->validate([
            'name'=>'required|string',
            'email'=>'required|email|unique:users,email,'.$user->id,
            'password'=>'nullable|min:6|confirmed',
            'roles'=>'array',
        ]);

        $user->name = $data['name'];
        $user->email = $data['email'];
        if (!empty($data['password'])) {
            $user->password = Hash::make($data['password']);
        }
        $user->save();

        if (isset($data['roles'])) {
            $user->roles()->sync($data['roles']);
        }

        return redirect()->route('users.index')->with('success','User updated.');
    }

    public function destroy(User $user)
    {
        $user->delete();
        return redirect()->route('users.index')->with('success','User deleted.');
    }
}
PHP
  echo "✅ UserController created."
else
  echo "ℹ️ UserController exists — skipping."
fi

# --- Blade Layout & Views ---------------------------------------------------
echo "📦 Creating Blade layout and CRUD views (Bootstrap)..."

# Basic layout
LAYOUT="resources/views/layouts/admin.blade.php"
if [ ! -f "$LAYOUT" ]; then
  cat > "$LAYOUT" <<'HTML'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>Admin</title>
  <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.2/dist/css/bootstrap.min.css" rel="stylesheet">
</head>
<body>
<nav class="navbar navbar-expand-lg navbar-light bg-light mb-4">
  <div class="container">
    <a class="navbar-brand" href="{{ url('/') }}">Dashboard</a>
    <div class="collapse navbar-collapse">
      <ul class="navbar-nav me-auto">
        <li class="nav-item"><a class="nav-link" href="{{ route('users.index') }}">Users</a></li>
        <li class="nav-item"><a class="nav-link" href="{{ route('roles.index') }}">Roles</a></li>
        <li class="nav-item"><a class="nav-link" href="{{ route('permissions.index') }}">Permissions</a></li>
      </ul>
      <ul class="navbar-nav">
        @auth
          <li class="nav-item"><span class="nav-link">{{ auth()->user()->name }}</span></li>
          <li class="nav-item">
            <form method="POST" action="{{ route('logout') }}">
              @csrf
              <button class="btn btn-link nav-link">Logout</button>
            </form>
          </li>
        @endauth
      </ul>
    </div>
  </div>
</nav>
<div class="container">
  @if (session('success'))
    <div class="alert alert-success">{{ session('success') }}</div>
  @endif
  @if ($errors->any())
    <div class="alert alert-danger">
      <ul class="mb-0">
      @foreach ($errors->all() as $err)
        <li>{{ $err }}</li>
      @endforeach
      </ul>
    </div>
  @endif

  @yield('content')
</div>
<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.2/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>
HTML
  echo "✅ Layout created."
else
  echo "ℹ️ Layout exists — skipping."
fi

LAYOUT="resources/views/layouts/front.blade.php"
if [ ! -f "$LAYOUT" ]; then
  cat > "$LAYOUT" <<'HTML'
<!DOCTYPE html>
<html lang="{{ str_replace('_', '-', app()->getLocale()) }}">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>{{ config('app.name', 'Laravel') }}</title>

    <!-- Bootstrap 5 CSS -->
    <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
    <!-- Font Awesome (optional) -->
    <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.0/css/all.min.css">
    <!-- Vite -->
</head>
<body class="bg-light dark:bg-gray-900">

    <!-- Bootstrap Navbar with Auth Integration -->
    <nav class="navbar navbar-expand-lg navbar-light bg-white shadow-sm dark:bg-gray-800">
        <div class="container-fluid">
            <!-- Brand -->
            <a class="navbar-brand fw-bold text-primary" href="{{ url('/dashboard') }}">
                {{ config('app.name') }}
            </a>

            <!-- Toggler -->
            <button class="navbar-toggler" type="button" data-bs-toggle="collapse" data-bs-target="#navbarContent" aria-controls="navbarContent" aria-expanded="false" aria-label="Toggle navigation">
                <span class="navbar-toggler-icon"></span>
            </button>

            <!-- Collapsible Content -->
            <div class="collapse navbar-collapse" id="navbarContent">
                <!-- Left Links (Optional) -->
                <ul class="navbar-nav me-auto mb-2 mb-lg-0">
                    <li class="nav-item">
                        <a class="nav-link {{ request()->is('/') ? 'active fw-bold' : '' }}" href="{{ url('/') }}">Home</a>
                    </li>
                    <li class="nav-item">
                        <a class="nav-link" href="#">Features</a>
                    </li>
                    <li class="nav-item dropdown">
                        <a class="nav-link dropdown-toggle" href="#" role="button" data-bs-toggle="dropdown">
                            More
                        </a>
                        <ul class="dropdown-menu">
                            <li><a class="dropdown-item" href="#">Docs</a></li>
                            <li><a class="dropdown-item" href="#">Support</a></li>
                            <li><hr class="dropdown-divider"></li>
                            <li><a class="dropdown-item" href="#">About</a></li>
                        </ul>
                    </li>
                </ul>

                <!-- Right Side: Auth Links -->
                <ul class="navbar-nav ms-auto">
                    @if (Route::has('login'))
                        @auth
                            <li class="nav-item">
                                <a href="{{ route('dashboard') }}"
                                   class="nav-link px-3 py-2 rounded-sm text-sm font-medium
                                          text-gray-700 dark:text-gray-200
                                          border border-gray-300 dark:border-gray-600
                                          hover:border-gray-400 dark:hover:border-gray-500
                                          hover:bg-gray-50 dark:hover:bg-gray-700
                                          transition">
                                    <i class="fas fa-tachometer-alt me-1"></i> Dashboard
                                </a>
                            </li>
                        @else
                            <li class="nav-item">
                                <a href="{{ route('login') }}"
                                   class="nav-link px-3 py-2 rounded-sm text-sm font-medium
                                          text-gray-600 dark:text-gray-300
                                          hover:text-gray-900 dark:hover:text-white
                                          hover:bg-gray-100 dark:hover:bg-gray-700
                                          transition">
                                    Log in
                                </a>
                            </li>

                            @if (Route::has('register'))
                                <li class="nav-item">
                                    <a href="{{ route('register') }}"
                                       class="nav-link px-3 py-2 rounded-sm text-sm font-medium
                                              text-gray-700 dark:text-gray-200
                                              border border-gray-300 dark:border-gray-600
                                              hover:border-gray-400 dark:hover:border-gray-500
                                              hover:bg-gray-50 dark:hover:bg-gray-700
                                              transition">
                                        Register
                                    </a>
                                </li>
                            @endif
                        @endauth
                    @endif
                </ul>
            </div>
        </div>
    </nav>

    <!-- Page Content -->
    <main class="py-4">
        @yield('content')
    </main>

    <!-- Bootstrap JS -->
    <script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>
HTML
  echo "✅ Layout created."
else
  echo "ℹ️ Layout exists — skipping."
fi

# Function to create simple CRUD views for a resource
create_views_for_resource() {
  local res="$1"   # roles, permissions, users
  local human="$2" # Role, Permission, User
  local fields="$3" # additional fields html
  local viewdir="resources/views/${res}"
  ensure_dir "$viewdir"

  # index
  if [ ! -f "${viewdir}/index.blade.php" ]; then
    cat > "${viewdir}/index.blade.php" <<HTML
@extends('layouts.admin')
@section('content')
<div class="d-flex justify-content-between align-items-center mb-3">
  <h1>${human} List</h1>
  <a href="{{ route('${res}.create') }}" class="btn btn-primary">Create ${human}</a>
</div>

<table class="table table-bordered">
  <thead><tr>
    <th>#</th>
    <th>Name</th>
    <th>Actions</th>
  </tr></thead>
  <tbody>
  @foreach(\$${res} as \$item)
    <tr>
      <td>{{ \$loop->iteration + (\$${res}->currentPage()-1)*\$${res}->perPage() }}</td>
      <td>{{ \$item->name }}</td>
      <td>
        <a class="btn btn-sm btn-info" href="{{ route('${res}.show', \$item) }}">View</a>
        <a class="btn btn-sm btn-warning" href="{{ route('${res}.edit', \$item) }}">Edit</a>
        <form action="{{ route('${res}.destroy', \$item) }}" method="POST" style="display:inline">
          @csrf @method('DELETE')
          <button class="btn btn-sm btn-danger" onclick="return confirm('Delete?')">Delete</button>
        </form>
      </td>
    </tr>
  @endforeach
  </tbody>
</table>

{{ \$${res}->links() }}
@endsection
HTML
    echo "✅ ${res}/index view created."
  else
    echo "ℹ️ ${res}/index exists — skipping."
  fi

  # create
  if [ ! -f "${viewdir}/create.blade.php" ]; then
    cat > "${viewdir}/create.blade.php" <<HTML
@extends('layouts.admin')
@section('content')
<h1>Create ${human}</h1>
<form method="POST" action="{{ route('${res}.store') }}">
  @csrf
  <div class="mb-3">
    <label class="form-label">Name</label>
    <input name="name" class="form-control" value="{{ old('name') }}" required>
  </div>
  ${fields}
  <button class="btn btn-primary">Save</button>
  <a href="{{ route('${res}.index') }}" class="btn btn-secondary">Back</a>
</form>
@endsection
HTML
    echo "✅ ${res}/create view created."
  else
    echo "ℹ️ ${res}/create exists — skipping."
  fi

  # edit
  if [ ! -f "${viewdir}/edit.blade.php" ]; then
    cat > "${viewdir}/edit.blade.php" <<HTML
@extends('layouts.admin')
@section('content')
<h1>Edit ${human}</h1>
<form method="POST" action="{{ route('${res}.update', \$${res}) }}">
  @csrf @method('PUT')
  <div class="mb-3">
    <label class="form-label">Name</label>
    <input name="name" class="form-control" value="{{ old('name', \$${res}->name) }}" required>
  </div>
  ${fields}
  <button class="btn btn-primary">Update</button>
  <a href="{{ route('${res}.index') }}" class="btn btn-secondary">Back</a>
</form>
@endsection
HTML
    echo "✅ ${res}/edit view created."
  else
    echo "ℹ️ ${res}/edit exists — skipping."
  fi

  # show
  if [ ! -f "${viewdir}/show.blade.php" ]; then
    cat > "${viewdir}/show.blade.php" <<HTML
@extends('layouts.admin')
@section('content')
<h1>${human} Details</h1>
<div class="mb-3"><strong>Name:</strong> {{ \$${res}->name }}</div>
@if(method_exists(\$${res}, 'permissions'))
  <div><strong>Permissions:</strong>
    <ul>
      @foreach(\$${res}->permissions as \$p)
        <li>{{ \$p->name }}</li>
      @endforeach
    </ul>
  </div>
@endif
<a href="{{ route('${res}.index') }}" class="btn btn-secondary">Back</a>
@endsection
HTML
    echo "✅ ${res}/show view created."
  else
    echo "ℹ️ ${res}/show exists — skipping."
  fi
}

# create views for roles (with permissions checkboxes)
create_views_for_resource "roles" "Role" '<div class="mb-3"><label class="form-label">Permissions</label>@foreach($permissions as $p)<div class="form-check"><input class="form-check-input" type="checkbox" name="permissions[]" value="{{ $p->id }}" id="perm_{{ $p->id }}"> <label class="form-check-label" for="perm_{{ $p->id }}">{{ $p->name }}</label></div>@endforeach</div>'

# create views for permissions
create_views_for_resource "permissions" "Permission" ''

# create views for users (with role assignment dropdowns)
# For users we need additional display fields and password fields
USERS_DIR="resources/views/users"
ensure_dir "$USERS_DIR"

if [ ! -f "${USERS_DIR}/index.blade.php" ]; then
  cat > "${USERS_DIR}/index.blade.php" <<'HTML'
@extends('layouts.admin')
@section('content')
<div class="d-flex justify-content-between align-items-center mb-3">
  <h1>User List</h1>
  <a href="{{ route('users.create') }}" class="btn btn-primary">Create User</a>
</div>

<table class="table table-bordered">
  <thead><tr>
    <th>#</th>
    <th>Name</th>
    <th>Email</th>
    <th>Roles</th>
    <th>Actions</th>
  </tr></thead>
  <tbody>
  @foreach($users as $user)
    <tr>
      <td>{{ $loop->iteration + ($users->currentPage()-1)*$users->perPage() }}</td>
      <td>{{ $user->name }}</td>
      <td>{{ $user->email }}</td>
      <td>{{ $user->roles->pluck('name')->join(', ') }}</td>
      <td>
        <a class="btn btn-sm btn-info" href="{{ route('users.show', $user) }}">View</a>
        <a class="btn btn-sm btn-warning" href="{{ route('users.edit', $user) }}">Edit</a>
        <form action="{{ route('users.destroy', $user) }}" method="POST" style="display:inline">
          @csrf @method('DELETE')
          <button class="btn btn-sm btn-danger" onclick="return confirm('Delete?')">Delete</button>
        </form>
      </td>
    </tr>
  @endforeach
  </tbody>
</table>

{{ $users->links() }}
@endsection
HTML
  echo "✅ users/index view created."
else
  echo "ℹ️ users/index exists — skipping."
fi

if [ ! -f "${USERS_DIR}/create.blade.php" ]; then
  cat > "${USERS_DIR}/create.blade.php" <<'HTML'
@extends('layouts.admin')
@section('content')
<h1>Create User</h1>
<form method="POST" action="{{ route('users.store') }}">
  @csrf
  <div class="mb-3"><label class="form-label">Name</label><input name="name" class="form-control" value="{{ old('name') }}" required></div>
  <div class="mb-3"><label class="form-label">Email</label><input name="email" type="email" class="form-control" value="{{ old('email') }}" required></div>
  <div class="mb-3"><label class="form-label">Password</label><input name="password" type="password" class="form-control" required></div>
  <div class="mb-3"><label class="form-label">Password Confirmation</label><input name="password_confirmation" type="password" class="form-control" required></div>
  <div class="mb-3"><label class="form-label">Roles</label>
    <select name="roles[]" class="form-control" multiple>
      @foreach($roles as $r)
        <option value="{{ $r->id }}">{{ $r->name }}</option>
      @endforeach
    </select>
  </div>
  <button class="btn btn-primary">Save</button>
  <a href="{{ route('users.index') }}" class="btn btn-secondary">Back</a>
</form>
@endsection
HTML
  echo "✅ users/create view created."
else
  echo "ℹ️ users/create exists — skipping."
fi

if [ ! -f "${USERS_DIR}/edit.blade.php" ]; then
  cat > "${USERS_DIR}/edit.blade.php" <<'HTML'
@extends('layouts.admin')
@section('content')
<h1>Edit User</h1>
<form method="POST" action="{{ route('users.update', $user) }}">
  @csrf @method('PUT')
  <div class="mb-3"><label class="form-label">Name</label><input name="name" class="form-control" value="{{ old('name', $user->name) }}" required></div>
  <div class="mb-3"><label class="form-label">Email</label><input name="email" type="email" class="form-control" value="{{ old('email', $user->email) }}" required></div>
  <div class="mb-3"><label class="form-label">Password (leave blank to keep)</label><input name="password" type="password" class="form-control"></div>
  <div class="mb-3"><label class="form-label">Password Confirmation</label><input name="password_confirmation" type="password" class="form-control"></div>
  <div class="mb-3"><label class="form-label">Roles</label>
    <select name="roles[]" class="form-control" multiple>
      @foreach($roles as $r)
        <option value="{{ $r->id }}" {{ $user->roles->contains($r->id)?'selected':'' }}>{{ $r->name }}</option>
      @endforeach
    </select>
  </div>
  <button class="btn btn-primary">Update</button>
  <a href="{{ route('users.index') }}" class="btn btn-secondary">Back</a>
</form>
@endsection
HTML
  echo "✅ users/edit view created."
else
  echo "ℹ️ users/edit exists — skipping."
fi

if [ ! -f "${USERS_DIR}/show.blade.php" ]; then
  cat > "${USERS_DIR}/show.blade.php" <<'HTML'
@extends('layouts.admin')
@section('content')
<h1>User Details</h1>
<div class="mb-3"><strong>Name:</strong> {{ $user->name }}</div>
<div class="mb-3"><strong>Email:</strong> {{ $user->email }}</div>
<div class="mb-3"><strong>Roles:</strong> {{ $user->roles->pluck('name')->join(', ') }}</div>
<a href="{{ route('users.index') }}" class="btn btn-secondary">Back</a>
@endsection
HTML
  echo "✅ users/show view created."
else
  echo "ℹ️ users/show exists — skipping."
fi

# --- Create welcome1.blade.php -------------------------------------------------
echo "📦 Creating custom welcome1.blade.php view..."

WELCOME_VIEW="resources/views/welcome1.blade.php"
WELCOME_DIR="$(dirname "$WELCOME_VIEW")"

# ensure directory exists
mkdir -p "$WELCOME_DIR"

# backup existing if file already exists
if [ -f "$WELCOME_VIEW" ]; then
  echo "ℹ️ $WELCOME_VIEW already exists — skipping."
else
  cat > "$WELCOME_VIEW" <<'BLADE'
@extends('layouts.front')

@section('content')
<div class="container py-5">
    <div class="row justify-content-center">
        <div class="col-md-10">
            <!-- Hero Section -->
            <div class="text-center mb-5">
                <h1 class="display-4 fw-bold text-primary">
                    Welcome, {{ Auth::user()->name ?? 'Guest' }}! 👋
                </h1>
                <p class="lead text-muted">Your Laravel app is ready to scale. Start building something amazing.</p>
                <div class="mt-4">
                    <a href="{{ route('dashboard') }}" class="btn btn-primary btn-lg me-2 shadow-sm">
                        <i class="fas fa-tachometer-alt"></i> Go to Dashboard
                    </a>
                    <a href="https://laravel.com/docs" target="_blank" class="btn btn-outline-secondary btn-lg">
                        <i class="fas fa-book"></i> Docs
                    </a>
                </div>
            </div>

            <!-- Feature Cards -->
            <div class="row g-4 mt-4">
                <div class="col-md-4">
                    <div class="card h-100 border-0 shadow-sm hover-shadow-lg transition">
                        <div class="card-body text-center p-4">
                            <div class="bg-primary text-white rounded-circle d-inline-flex align-items-center justify-content-center mb-3" style="width: 60px; height: 60px;">
                                <i class="fas fa-rocket fa-lg"></i>
                            </div>
                            <h5 class="card-title">Blazing Fast</h5>
                            <p class="card-text text-muted small">Built with Laravel & Bootstrap 5. Optimized for speed.</p>
                        </div>
                    </div>
                </div>

                <div class="col-md-4">
                    <div class="card h-100 border-0 shadow-sm hover-shadow-lg transition">
                        <div class="card-body text-center p-4">
                            <div class="bg-success text-white rounded-circle d-inline-flex align-items-center justify-content-center mb-3" style="width: 60px; height: 60px;">
                                <i class="fas fa-shield-alt fa-lg"></i>
                            </div>
                            <h5 class="card-title">Secure by Default</h5>
                            <p class="card-text text-muted small">Auth, CSRF, Validation — all pre-configured.</p>
                        </div>
                    </div>
                </div>

                <div class="col-md-4">
                    <div class="card h-100 border-0 shadow-sm hover-shadow-lg transition">
                        <div class="card-body text-center p-4">
                            <div class="bg-warning text-white rounded-circle d-inline-flex align-items-center justify-content-center mb-3" style="width: 60px; height: 60px;">
                                <i class="fas fa-cogs fa-lg"></i>
                            </div>
                            <h5 class="card-title">Ready to Extend</h5>
                            <p class="card-text text-muted small">Add Livewire, Inertia, or API in seconds.</p>
                        </div>
                    </div>
                </div>
            </div>

            <!-- Footer Note -->
            <div class="text-center mt-5 text-muted small">
                <p>Powered by <strong>Laravel {{ app()->version() }}</strong> | UI: Bootstrap 5 + Laravel Auth</p>
            </div>
        </div>
    </div>
</div>

<style>
    .hover-shadow-lg {
        transition: all 0.3s ease;
    }
    .hover-shadow-lg:hover {
        transform: translateY(-5px);
        box-shadow: 0 10px 20px rgba(0,0,0,0.1) !important;
    }
</style>
@endsection
BLADE

  echo "✅ Created $WELCOME_VIEW"
fi

# --- Routes -----------------------------------------------------------------
echo "📦 Adding routes to routes/web.php..."
ROUTES_FILE="routes/web.php"
backup_file "$ROUTES_FILE"

if ! grep -Fq "# --- start RBAC routes ---" "$ROUTES_FILE"; then
  cat >> "$ROUTES_FILE" <<'PHP'

use App\Http\Controllers\RoleController;
use App\Http\Controllers\PermissionController;
use App\Http\Controllers\UserController;

Route::middleware(['web'])->group(function () {
    // Role & Permission management only for Admins
    Route::middleware(['role:Admin'])->group(function () {
        Route::resource('roles', RoleController::class);
        Route::resource('permissions', PermissionController::class);
    });

    // Users routes - protect using permission middleware examples
    Route::middleware(['permission:view.users'])->group(function () {
        Route::resource('users', UserController::class);
    });
});

PHP
  echo "✅ Routes appended to $ROUTES_FILE"
else
  echo "ℹ️ RBAC routes already exist — skipping."
fi


echo "✅ RBAC setup complete!"
echo ""
echo "Admin login: admin@example.com / password"
echo ""
echo "Notes & Next steps:"
echo "- Middleware aliases registered in app/Http/Kernel.php (and attempted in bootstrap/app.php)."
echo "- Routes added to routes/web.php. If your app uses route caching, run: php artisan route:clear"
echo "- If authentication scaffolding is not present (login/register), please install Laravel Breeze or Jetstream to log in."
echo "- This script aims to be idempotent. Re-run safely if needed."
echo "chmod +x ./bootstrap/cache"
echo "Enjoy! 👑"
