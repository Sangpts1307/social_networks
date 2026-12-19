<!doctype html>
<html lang="vi">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <title>{{ $title }} · Xem trước</title>
    <style>
        :root { color-scheme: light; }
        body { font: 15px/1.7 system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; color: #1e293b; background: #f1f5f9; margin: 0; }
        header { position: sticky; top: 0; z-index: 10; background: #fff; border-bottom: 1px solid #e2e8f0; padding: 14px max(24px, calc((100vw - 920px)/2)); display: flex; justify-content: space-between; gap: 20px; align-items: center; }
        header h1 { font-size: 18px; line-height: 1.35; margin: 0; color: #0f172a; }
        header a { color: #b45309; font-weight: 600; font-size: 14px; text-decoration: none; white-space: nowrap; padding: 7px 14px; border: 1px solid #f59e0b44; border-radius: 8px; background: #fffbeb; }
        header a:hover { background: #fef3c7; }
        main { max-width: 920px; margin: 24px auto 48px; background: #fff; border: 1px solid #e2e8f0; border-radius: 12px; padding: 36px 48px; box-shadow: 0 2px 10px rgba(15, 23, 42, .05); }
        .doc-title { font-size: 24px; font-weight: 700; line-height: 1.3; color: #0f172a; margin: 0 0 8px; }
        .doc-subtitle { font-size: 14px; color: #64748b; margin: 0 0 20px; }
        h2 { font-size: 18px; font-weight: 700; color: #0f172a; margin: 28px 0 10px; padding-bottom: 6px; border-bottom: 1px solid #e2e8f0; }
        h3 { font-size: 16px; font-weight: 700; color: #1e293b; margin: 20px 0 8px; }
        h4 { font-size: 15px; font-weight: 600; color: #334155; margin: 16px 0 6px; }
        p { margin: 0 0 12px; }
        ul, ol { margin: 0 0 16px; padding-left: 22px; }
        li { margin-bottom: 6px; }
        .table-wrap { overflow-x: auto; margin: 14px 0 20px; border: 1px solid #e2e8f0; border-radius: 8px; }
        table { width: 100%; border-collapse: collapse; font-size: 14px; text-align: left; }
        th, td { padding: 10px 14px; border-bottom: 1px solid #e2e8f0; border-right: 1px solid #e2e8f0; vertical-align: top; }
        th:last-child, td:last-child { border-right: none; }
        tr:last-child td { border-bottom: none; }
        thead th { background: #f8fafc; font-weight: 600; color: #0f172a; }
        tbody tr:nth-child(even) td { background: #fafbfc; }
        @media (max-width: 700px) {
            header { padding: 14px 16px; flex-wrap: wrap; }
            main { margin: 12px; padding: 20px; }
        }
    </style>
</head>
<body>
<header>
    <h1>{{ $title }}</h1>
    <a href="{{ route('admin.knowledge-documents.file', ['documentId' => $documentId, 'download' => 1]) }}">Tải tệp DOCX gốc ↓</a>
</header>
<main>
    @forelse ($blocks as $block)
        @if ($block['type'] === 'doc_title')
            <div class="doc-title">{!! $block['html'] !!}</div>
        @elseif ($block['type'] === 'subtitle')
            <div class="doc-subtitle">{!! $block['html'] !!}</div>
        @elseif ($block['type'] === 'h2')
            <h2>{!! $block['html'] !!}</h2>
        @elseif ($block['type'] === 'h3')
            <h3>{!! $block['html'] !!}</h3>
        @elseif ($block['type'] === 'h4')
            <h4>{!! $block['html'] !!}</h4>
        @elseif ($block['type'] === 'ul')
            <ul>
                @foreach ($block['items'] as $item)
                    <li>{!! $item !!}</li>
                @endforeach
            </ul>
        @elseif ($block['type'] === 'ol')
            <ol>
                @foreach ($block['items'] as $item)
                    <li>{!! $item !!}</li>
                @endforeach
            </ol>
        @elseif ($block['type'] === 'table')
            <div class="table-wrap">
                <table>
                    @if (count($block['rows']) > 0)
                        <thead>
                            <tr>
                                @foreach ($block['rows'][0] as $cell)
                                    <th>{!! $cell !!}</th>
                                @endforeach
                            </tr>
                        </thead>
                    @endif
                    @if (count($block['rows']) > 1)
                        <tbody>
                            @foreach (array_slice($block['rows'], 1) as $row)
                                <tr>
                                    @foreach ($row as $cell)
                                        <td>{!! $cell !!}</td>
                                    @endforeach
                                </tr>
                            @endforeach
                        </tbody>
                    @endif
                </table>
            </div>
        @else
            <p>{!! $block['html'] !!}</p>
        @endif
    @empty
        <p>Tài liệu không có nội dung để xem trước.</p>
    @endforelse
</main>
</body>
</html>
