#!/bin/bash

echo "Laravel Frontend Setup Wizard"
echo "---------------------------------"
echo "Choose the frontend setup type:"
echo "1) Laravel Breeze (recommended for Laravel 11+)"
echo "2) Laravel UI (Bootstrap + Auth)"
read -p "Enter your choice [1 or 2]: " choice

echo ""
echo "Setting up your Laravel project..."

if [ "$choice" == "1" ]; then
  echo "Installing Laravel Breeze..."
  composer require laravel/breeze --quiet
  php artisan breeze:install
  
  echo ""
  read -p "Choose your stack (blade, react, vue, inertia): " stack
  php artisan breeze:install $stack --quiet
  
  echo "Breeze setup complete!"

elif [ "$choice" == "2" ]; then
  echo "Installing Laravel UI (Bootstrap + Auth)..."
  composer require laravel/ui --quiet
  php artisan ui bootstrap --auth --quiet
  
  echo "Laravel UI + Bootstrap + Auth setup complete!"
else
  echo "Invalid choice. Exiting."
  exit 1
fi

echo ""
echo "Installing frontend dependencies..."
npm ci --prefer-offline --no-audit --no-fund --silent

echo ""
echo "Building assets (production mode)..."
NODE_ENV=production npm run build --silent

echo ""
echo "DONE! Frontend setup complete successfully!"
