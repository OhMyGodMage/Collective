#include "blobgroup.hpp"
#include <QtGlobal>

#include "blobinvertedrect.hpp"
#include "blobshape.hpp"

namespace caelestia::blobs {

BlobGroup::BlobGroup(QObject* parent)
    : QObject(parent) {}

BlobGroup::~BlobGroup() {
    for (auto* shape : std::as_const(m_shapes))
        shape->m_group = nullptr;
    if (m_invertedRect)
        static_cast<BlobShape*>(m_invertedRect)->m_group = nullptr;
}

qreal BlobGroup::smoothing() const {
    return m_smoothing;
}

void BlobGroup::setSmoothing(qreal s) {
    if (qFuzzyCompare(m_smoothing, s))
        return;
    m_smoothing = s;
    emit smoothingChanged();
    markDirty();
}

QColor BlobGroup::color() const {
    return m_color;
}

void BlobGroup::setColor(const QColor& c) {
    if (m_color == c)
        return;
    m_color = c;
    emit colorChanged();
    markDirty();
}


QColor BlobGroup::gradientStart() const { return m_gradientStart; }
void BlobGroup::setGradientStart(const QColor& c) {
    if (m_gradientStart == c) return;
    m_gradientStart = c;
    emit gradientStartChanged();
    markDirty();
}
QColor BlobGroup::gradientMid() const { return m_gradientMid; }
void BlobGroup::setGradientMid(const QColor& c) {
    if (m_gradientMid == c) return;
    m_gradientMid = c;
    emit gradientMidChanged();
    markDirty();
}
QColor BlobGroup::gradientEnd() const { return m_gradientEnd; }
void BlobGroup::setGradientEnd(const QColor& c) {
    if (m_gradientEnd == c) return;
    m_gradientEnd = c;
    emit gradientEndChanged();
    markDirty();
}
int BlobGroup::gradientMode() const { return m_gradientMode; }
void BlobGroup::setGradientMode(int mode) {
    mode = qBound(0, mode, 4);
    if (m_gradientMode == mode) return;
    m_gradientMode = mode;
    emit gradientModeChanged();
    markDirty();
}
qreal BlobGroup::gradientStrength() const { return m_gradientStrength; }
void BlobGroup::setGradientStrength(qreal value) {
    value = qBound<qreal>(0.0, value, 1.0);
    if (qFuzzyCompare(m_gradientStrength, value)) return;
    m_gradientStrength = value;
    emit gradientStrengthChanged();
    markDirty();
}
qreal BlobGroup::gradientOriginX() const { return m_gradientOriginX; }
void BlobGroup::setGradientOriginX(qreal value) {
    if (qFuzzyCompare(m_gradientOriginX, value)) return;
    m_gradientOriginX = value;
    emit gradientOriginXChanged();
    markDirty();
}
qreal BlobGroup::gradientOriginY() const { return m_gradientOriginY; }
void BlobGroup::setGradientOriginY(qreal value) {
    if (qFuzzyCompare(m_gradientOriginY, value)) return;
    m_gradientOriginY = value;
    emit gradientOriginYChanged();
    markDirty();
}
qreal BlobGroup::gradientExtentX() const { return m_gradientExtentX; }
void BlobGroup::setGradientExtentX(qreal value) {
    value = qMax<qreal>(1.0, value);
    if (qFuzzyCompare(m_gradientExtentX, value)) return;
    m_gradientExtentX = value;
    emit gradientExtentXChanged();
    markDirty();
}
qreal BlobGroup::gradientExtentY() const { return m_gradientExtentY; }
void BlobGroup::setGradientExtentY(qreal value) {
    value = qMax<qreal>(1.0, value);
    if (qFuzzyCompare(m_gradientExtentY, value)) return;
    m_gradientExtentY = value;
    emit gradientExtentYChanged();
    markDirty();
}

bool BlobGroup::cornerFill() const {
    return m_cornerFill;
}

void BlobGroup::setCornerFill(bool e) {
    if (m_cornerFill == e)
        return;
    m_cornerFill = e;
    emit cornerFillChanged();
    markDirty();
}

void BlobGroup::addShape(BlobShape* shape) {
    if (!shape || m_shapes.contains(shape))
        return;
    m_shapes.append(shape);
    markDirty();
}

void BlobGroup::removeShape(BlobShape* shape) {
    m_shapes.removeOne(shape);
    markDirty();
}

void BlobGroup::setInvertedRect(BlobInvertedRect* rect) {
    if (m_invertedRect == rect)
        return;
    m_invertedRect = rect;
    markDirty();
}

void BlobGroup::clearInvertedRect(BlobInvertedRect* rect) {
    if (m_invertedRect != rect)
        return;
    m_invertedRect = nullptr;
    markDirty();
}

const QList<BlobShape*>& BlobGroup::shapes() const {
    return m_shapes;
}

BlobInvertedRect* BlobGroup::invertedRect() const {
    return m_invertedRect;
}

void BlobGroup::markDirty() {
    m_physicsUpdated = false;
    for (auto* shape : std::as_const(m_shapes)) {
        shape->polish();
        shape->update();
    }
    if (m_invertedRect) {
        static_cast<BlobShape*>(m_invertedRect)->polish();
        static_cast<BlobShape*>(m_invertedRect)->update();
    }
}

void BlobGroup::markShapeDirty(BlobShape* source) {
    m_physicsUpdated = false;

    source->polish();
    source->update();

    // Use cached padded rects to find spatial neighbors
    const float pad = static_cast<float>(m_smoothing) * 2.0f;
    const QRectF srcRect(static_cast<double>(source->m_cachedPaddedX - pad),
        static_cast<double>(source->m_cachedPaddedY - pad), static_cast<double>(source->m_cachedPaddedW + pad * 2.0f),
        static_cast<double>(source->m_cachedPaddedH + pad * 2.0f));

    for (auto* shape : std::as_const(m_shapes)) {
        if (shape == source)
            continue;
        const QRectF otherRect(static_cast<double>(shape->m_cachedPaddedX), static_cast<double>(shape->m_cachedPaddedY),
            static_cast<double>(shape->m_cachedPaddedW), static_cast<double>(shape->m_cachedPaddedH));
        if (srcRect.intersects(otherRect)) {
            shape->polish();
            shape->update();
        }
    }

    if (m_invertedRect && static_cast<BlobShape*>(m_invertedRect) != source) {
        static_cast<BlobShape*>(m_invertedRect)->polish();
        static_cast<BlobShape*>(m_invertedRect)->update();
    }
}

void BlobGroup::ensurePhysicsUpdated() {
    if (m_physicsUpdated)
        return;
    m_physicsUpdated = true;
    for (auto* shape : std::as_const(m_shapes))
        shape->updatePhysics();
}

} // namespace caelestia::blobs
