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
