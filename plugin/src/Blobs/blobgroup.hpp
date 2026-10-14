#pragma once

#include <qcolor.h>
#include <qlist.h>
#include <qobject.h>
#include <qqmlengine.h>

namespace caelestia::blobs {

class BlobShape;
class BlobInvertedRect;

class BlobGroup : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(qreal smoothing READ smoothing WRITE setSmoothing NOTIFY smoothingChanged)
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY colorChanged)
    Q_PROPERTY(QColor gradientStart READ gradientStart WRITE setGradientStart NOTIFY gradientStartChanged)
    Q_PROPERTY(QColor gradientMid READ gradientMid WRITE setGradientMid NOTIFY gradientMidChanged)
    Q_PROPERTY(QColor gradientEnd READ gradientEnd WRITE setGradientEnd NOTIFY gradientEndChanged)
    Q_PROPERTY(int gradientMode READ gradientMode WRITE setGradientMode NOTIFY gradientModeChanged)
    Q_PROPERTY(qreal gradientStrength READ gradientStrength WRITE setGradientStrength NOTIFY gradientStrengthChanged)
    Q_PROPERTY(qreal gradientOriginX READ gradientOriginX WRITE setGradientOriginX NOTIFY gradientOriginXChanged)
    Q_PROPERTY(qreal gradientOriginY READ gradientOriginY WRITE setGradientOriginY NOTIFY gradientOriginYChanged)
    Q_PROPERTY(qreal gradientExtentX READ gradientExtentX WRITE setGradientExtentX NOTIFY gradientExtentXChanged)
    Q_PROPERTY(qreal gradientExtentY READ gradientExtentY WRITE setGradientExtentY NOTIFY gradientExtentYChanged)
    Q_PROPERTY(bool cornerFill READ cornerFill WRITE setCornerFill NOTIFY cornerFillChanged)

public:
    explicit BlobGroup(QObject* parent = nullptr);
    ~BlobGroup() override;

    [[nodiscard]] qreal smoothing() const;
    void setSmoothing(qreal s);

    [[nodiscard]] QColor color() const;
    void setColor(const QColor& c);

    [[nodiscard]] QColor gradientStart() const;
    void setGradientStart(const QColor& c);
    [[nodiscard]] QColor gradientMid() const;
    void setGradientMid(const QColor& c);
    [[nodiscard]] QColor gradientEnd() const;
    void setGradientEnd(const QColor& c);
    [[nodiscard]] int gradientMode() const;
    void setGradientMode(int mode);
    [[nodiscard]] qreal gradientStrength() const;
    void setGradientStrength(qreal value);
    [[nodiscard]] qreal gradientOriginX() const;
    void setGradientOriginX(qreal value);
    [[nodiscard]] qreal gradientOriginY() const;
    void setGradientOriginY(qreal value);
    [[nodiscard]] qreal gradientExtentX() const;
    void setGradientExtentX(qreal value);
    [[nodiscard]] qreal gradientExtentY() const;
    void setGradientExtentY(qreal value);

    [[nodiscard]] bool cornerFill() const;
    void setCornerFill(bool e);

    void addShape(BlobShape* shape);
    void removeShape(BlobShape* shape);

    void setInvertedRect(BlobInvertedRect* rect);
    void clearInvertedRect(BlobInvertedRect* rect);

    [[nodiscard]] const QList<BlobShape*>& shapes() const;
    [[nodiscard]] BlobInvertedRect* invertedRect() const;

    void markDirty();
    void markShapeDirty(BlobShape* source);
    void ensurePhysicsUpdated();

signals:
    void smoothingChanged();
    void colorChanged();
    void gradientStartChanged();
    void gradientMidChanged();
    void gradientEndChanged();
    void gradientModeChanged();
    void gradientStrengthChanged();
    void gradientOriginXChanged();
    void gradientOriginYChanged();
    void gradientExtentXChanged();
    void gradientExtentYChanged();
    void cornerFillChanged();

private:
    qreal m_smoothing = 32.0;
    QColor m_color{ 0x44, 0x88, 0xff };
    QColor m_gradientStart{ 0xc4, 0xa3, 0x6a };
    QColor m_gradientMid{ 0xa9, 0x97, 0xc7 };
    QColor m_gradientEnd{ 0x6a, 0xa9, 0xc4 };
    int m_gradientMode = 0;
    qreal m_gradientStrength = 0.0;
    qreal m_gradientOriginX = 0.0;
    qreal m_gradientOriginY = 0.0;
    qreal m_gradientExtentX = 1.0;
    qreal m_gradientExtentY = 1.0;
    bool m_cornerFill = true;
    QList<BlobShape*> m_shapes;
    BlobInvertedRect* m_invertedRect = nullptr;
    bool m_physicsUpdated = false;
};

} // namespace caelestia::blobs
