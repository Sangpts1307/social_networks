<?php

namespace App\Services;

use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;

class AiGatewayClient
{
    public function send(string $method, string $path, string $token, array $payload = []): ?array
    {
        try {
            $response = Http::acceptJson()->asJson()->timeout(20)
                ->withToken($token)->baseUrl(rtrim((string) config('services.identity_gateway.url'), '/'))
                ->send($method, '/api/v1/ai/'.$path, $payload === [] ? [] : ['json' => $payload]);
            return $response->successful() && is_array($response->json()) ? $response->json() : null;
        } catch (ConnectionException) {
            return null;
        }
    }
}
