<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;

/**
 * Auth mobile via Sanctum personal access tokens.
 * Endpoint: POST /api/v1/auth/login, POST /api/v1/auth/logout.
 */
class AuthApiController extends Controller
{
    public function login(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'email' => 'required|email',
            'password' => 'required|string',
            // Nama perangkat utk identifikasi token (mis. "Pixel - Flutter")
            'device_name' => 'nullable|string|max:100',
        ]);

        $user = \App\Models\User::where('email', $validated['email'])->first();

        if (! $user || ! Hash::check($validated['password'], $user->password)) {
            throw ValidationException::withMessages([
                'email' => 'Email atau password salah.',
            ]);
        }

        $token = $user->createToken($validated['device_name'] ?? 'mobile');

        return response()->json([
            'token' => $token->plainTextToken,
            'user' => [
                'id' => $user->id,
                'name' => $user->name,
                'email' => $user->email,
                'role' => $user->role,
            ],
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        // Hapus token yang dipakai request ini saja
        $request->user()->currentAccessToken()->delete();

        return response()->json(['ok' => true]);
    }
}
