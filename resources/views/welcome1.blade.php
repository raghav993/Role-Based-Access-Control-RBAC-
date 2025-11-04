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
