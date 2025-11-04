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
            <a class="navbar-brand fw-bold text-primary" href="{{ url('/') }}">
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
