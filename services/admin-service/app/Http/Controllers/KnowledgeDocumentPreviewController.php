<?php

namespace App\Http\Controllers;

use App\Services\LearningGatewayClient;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;

class KnowledgeDocumentPreviewController extends Controller
{
    public function __invoke(Request $request, string $documentId)
    {
        abort_unless($request->user('admin')?->can('learning.documents.read'), 403);
        abort_unless(Str::isUuid($documentId), 404);
        $result = app(LearningGatewayClient::class)->get("documents/{$documentId}/file-url?disposition=inline", (string) session('admin.identity_token'));
        $url = $result['data']['url'] ?? null;
        abort_unless(is_string($url), 404);
        $contentType = strtolower((string) strtok((string) ($result['data']['mime_type'] ?? ''), ';'));
        if ($contentType === 'application/pdf' || str_contains(strtolower($url), '.pdf')) {
            return redirect()->away($url);
        }
        $file = Http::timeout(20)->get($url);
        abort_unless($file->successful(), 502, 'Không tải được tệp gốc từ kho lưu trữ.');
        $temporary = tempnam(sys_get_temp_dir(), 'kb-preview-');
        abort_unless($temporary, 500);
        try {
            file_put_contents($temporary, $file->body());
            $zip = new \ZipArchive();
            if ($zip->open($temporary) !== true) {
                return redirect()->away($url);
            }
            try {
                $xml = $zip->getFromName('word/document.xml');
            } finally {
                $zip->close();
            }
            abort_unless(is_string($xml), 422, 'Tệp DOCX không có nội dung hợp lệ.');
            $dom = new \DOMDocument();
            abort_unless(@$dom->loadXML($xml, LIBXML_NONET), 422, 'Không đọc được nội dung DOCX.');
            $xpath = new \DOMXPath($dom);
            $xpath->registerNamespace('w', 'http://schemas.openxmlformats.org/wordprocessingml/2006/main');

            $blocks = $this->extractBlocks($xpath);

            return response()->view('knowledge-document-preview', [
                'title' => mb_substr((string) $request->query('name', 'Tài liệu tri thức'), 0, 200),
                'blocks' => $blocks,
                'documentId' => $documentId,
            ])->header('Cache-Control', 'private, no-store');
        } finally {
            @unlink($temporary);
        }
    }

    /** @return array<int, array<string, mixed>> */
    private function extractBlocks(\DOMXPath $xpath): array
    {
        $blocks = [];
        $pendingList = null;

        $flushList = static function () use (&$blocks, &$pendingList): void {
            if ($pendingList !== null) {
                $blocks[] = $pendingList;
                $pendingList = null;
            }
        };

        foreach ($xpath->query('//w:body/*') as $node) {
            if ($node->localName === 'p') {
                $html = $this->renderParagraphRuns($xpath, $node);
                if (trim(strip_tags($html)) === '') {
                    continue;
                }

                $styleNode = $xpath->query('.//w:pPr/w:pStyle/@w:val', $node)->item(0);
                $style = $styleNode ? strtolower($styleNode->nodeValue) : '';
                $hasNumPr = $xpath->query('.//w:pPr/w:numPr', $node)->length > 0;

                if (str_contains($style, 'list') || $hasNumPr) {
                    $listType = str_contains($style, 'number') ? 'ol' : 'ul';
                    if ($pendingList === null || $pendingList['type'] !== $listType) {
                        $flushList();
                        $pendingList = ['type' => $listType, 'items' => []];
                    }
                    $pendingList['items'][] = $html;

                    continue;
                }

                $flushList();

                $type = match (true) {
                    $style === 'title' => 'doc_title',
                    $style === 'subtitle' => 'subtitle',
                    str_starts_with($style, 'heading1') || $style === 'heading 1' => 'h2',
                    str_starts_with($style, 'heading2') || $style === 'heading 2' => 'h3',
                    str_starts_with($style, 'heading') => 'h4',
                    default => 'p',
                };

                $blocks[] = ['type' => $type, 'html' => $html];
            } elseif ($node->localName === 'tbl') {
                $flushList();
                $rows = [];
                foreach ($xpath->query('./w:tr', $node) as $tr) {
                    $cells = [];
                    foreach ($xpath->query('./w:tc', $tr) as $tc) {
                        $cellParts = [];
                        foreach ($xpath->query('./w:p', $tc) as $cellP) {
                            $pHtml = $this->renderParagraphRuns($xpath, $cellP);
                            if (trim(strip_tags($pHtml)) !== '') {
                                $cellParts[] = $pHtml;
                            }
                        }
                        $cells[] = implode('<br>', $cellParts);
                    }
                    if ($cells !== []) {
                        $rows[] = $cells;
                    }
                }
                if ($rows !== []) {
                    $blocks[] = ['type' => 'table', 'rows' => $rows];
                }
            }
        }

        $flushList();

        return $blocks;
    }

    private function renderParagraphRuns(\DOMXPath $xpath, \DOMNode $paragraph): string
    {
        $out = '';
        foreach ($xpath->query('.//w:r', $paragraph) as $run) {
            $text = '';
            foreach ($xpath->query('./w:t | ./w:br | ./w:tab', $run) as $child) {
                $text .= match ($child->localName) {
                    'br' => "\n",
                    'tab' => ' ',
                    default => $child->textContent,
                };
            }
            if ($text === '') {
                continue;
            }
            $escaped = nl2br(e($text), false);
            $boldNode = $xpath->query('./w:rPr/w:b', $run)->item(0);
            $italicNode = $xpath->query('./w:rPr/w:i', $run)->item(0);
            $isBold = $boldNode !== null && ! in_array(strtolower((string) $boldNode->attributes?->getNamedItem('val')?->nodeValue), ['0', 'false'], true);
            $isItalic = $italicNode !== null && ! in_array(strtolower((string) $italicNode->attributes?->getNamedItem('val')?->nodeValue), ['0', 'false'], true);

            if ($isBold) {
                $escaped = '<strong>'.$escaped.'</strong>';
            }
            if ($isItalic) {
                $escaped = '<em>'.$escaped.'</em>';
            }
            $out .= $escaped;
        }

        return $out;
    }
}
