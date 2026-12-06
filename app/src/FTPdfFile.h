#pragma once

#include <QPdfDocument>
#include <QString>

QPdfDocument::Error LoadPdfDocument(QPdfDocument& Document, const QString& Path);

// Closing a PDFium document costs tens of milliseconds on a phone, so it happens on a pool thread.
// Call it from the thread the document belongs to.
void DeletePdfDocumentInBackground(QPdfDocument* Document);
