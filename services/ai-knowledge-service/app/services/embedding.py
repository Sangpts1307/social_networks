"""Gemini text embeddings; lexical search remains available during quota failures."""
import json
from urllib.request import Request, build_opener
from app.core.config import get_settings
from app.services.provider import NoRedirect


def embed(text, *, query=False):
    settings = get_settings()
    if not settings.gemini_api_key:
        return None
    model = 'gemini-embedding-001'
    payload = {'model': 'models/' + model,
               'content': {'parts': [{'text': text[:5000]}]},
               'taskType': 'RETRIEVAL_QUERY' if query else 'RETRIEVAL_DOCUMENT',
               'outputDimensionality': 768}
    url = settings.gemini_api_base_url.rstrip('/') + '/models/' + model + ':embedContent'
    request = Request(url, data=json.dumps(payload).encode(), method='POST',
                      headers={'x-goog-api-key': settings.gemini_api_key,
                               'Content-Type': 'application/json'})
    with build_opener(NoRedirect).open(request, timeout=settings.ai_timeout_seconds) as response:
        values = json.load(response)['embedding']['values']
    if len(values) != 768:
        raise ValueError('Unexpected embedding size')
    return values


def embed_many(texts):
    """Embed a bounded batch of source chunks in one Gemini request."""
    if not texts:
        return []
    settings = get_settings()
    if not settings.gemini_api_key:
        return [None] * len(texts)
    model = 'gemini-embedding-001'
    payload = {'requests': [
        {'model': 'models/' + model, 'content': {'parts': [{'text': text[:5000]}]},
         'taskType': 'RETRIEVAL_DOCUMENT', 'outputDimensionality': 768}
        for text in texts
    ]}
    request = Request(settings.gemini_api_base_url.rstrip('/') + '/models/' + model + ':batchEmbedContents',
                      data=json.dumps(payload).encode(), method='POST',
                      headers={'x-goog-api-key': settings.gemini_api_key, 'Content-Type': 'application/json'})
    with build_opener(NoRedirect).open(request, timeout=max(settings.ai_timeout_seconds, 45)) as response:
        vectors = [item['values'] for item in json.load(response)['embeddings']]
    if len(vectors) != len(texts) or any(len(vector) != 768 for vector in vectors):
        raise ValueError('Unexpected batch embedding response')
    return vectors
