-- MySQL Workbench Forward Engineering

SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0;
SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0;
SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';

-- -----------------------------------------------------
-- Schema ecommerce_marketplace
-- -----------------------------------------------------
-- E-commerce Marketplace logical data model. Manages sellers, buyers, products, orders, payments, delivery, and discounts.

-- -----------------------------------------------------
-- Schema ecommerce_marketplace
--
-- E-commerce Marketplace logical data model. Manages sellers, buyers, products, orders, payments, delivery, and discounts.
-- -----------------------------------------------------
CREATE SCHEMA IF NOT EXISTS `ecommerce_marketplace` ;
USE `ecommerce_marketplace` ;

-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`users`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`users` (
  `user_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `email` VARCHAR(255) NOT NULL,
  `username` VARCHAR(100) NOT NULL,
  `password_hash` VARCHAR(255) NOT NULL,
  `full_name` VARCHAR(200) NOT NULL,
  `phone` VARCHAR(20) NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `is_active` TINYINT NOT NULL DEFAULT 1,
  PRIMARY KEY (`user_id`),
  UNIQUE INDEX `email_UNIQUE` (`email` ASC) VISIBLE,
  UNIQUE INDEX `username_UNIQUE` (`username` ASC) VISIBLE)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Registered platform users. Can act as buyers and/or sellers.';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`addresses`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`addresses` (
  `address_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `user_id` INT UNSIGNED NOT NULL,
  `country` VARCHAR(100) NOT NULL,
  `city` VARCHAR(100) NOT NULL,
  `street` VARCHAR(200) NOT NULL,
  `zip_code` VARCHAR(20) NULL,
  `is_default` TINYINT NOT NULL DEFAULT 0,
  PRIMARY KEY (`address_id`),
  INDEX `fk_addresses_user_idx` (`user_id` ASC) VISIBLE,
  CONSTRAINT `fk_addresses_user`
    FOREIGN KEY (`user_id`)
    REFERENCES `ecommerce_marketplace`.`users` (`user_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Delivery addresses linked to users. Supports multiple addresses per user.';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`categories`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`categories` (
  `category_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `parent_category_id` INT UNSIGNED NULL,
  `name` VARCHAR(100) NOT NULL,
  `description` TEXT NULL,
  PRIMARY KEY (`category_id`),
  UNIQUE INDEX `name_UNIQUE` (`name` ASC) VISIBLE,
  INDEX `fk_categories_categories1_idx` (`parent_category_id` ASC) VISIBLE,
  CONSTRAINT `fk_categories_categories1`
    FOREIGN KEY (`parent_category_id`)
    REFERENCES `ecommerce_marketplace`.`categories` (`category_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Product categories with optional self-referential hierarchy for subcategories.';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`products`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`products` (
  `product_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `seller_id` INT UNSIGNED NOT NULL,
  `category_id` INT UNSIGNED NOT NULL,
  `name` VARCHAR(255) NOT NULL,
  `description` TEXT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`product_id`),
  INDEX `fk_products_users1_idx` (`seller_id` ASC) VISIBLE,
  INDEX `fk_products_categories1_idx` (`category_id` ASC) VISIBLE,
  CONSTRAINT `fk_products_users1`
    FOREIGN KEY (`seller_id`)
    REFERENCES `ecommerce_marketplace`.`users` (`user_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION,
  CONSTRAINT `fk_products_categories1`
    FOREIGN KEY (`category_id`)
    REFERENCES `ecommerce_marketplace`.`categories` (`category_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Products listed by sellers. Price history is stored separately.';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`product_price_history`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`product_price_history` (
  `price_history_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `product_id` INT UNSIGNED NOT NULL,
  `price` DECIMAL(10,2) NOT NULL,
  `valid_from` TIMESTAMP NOT NULL,
  `valid_to` TIMESTAMP NULL,
  PRIMARY KEY (`price_history_id`),
  INDEX `fk_product_price_history_products1_idx` (`product_id` ASC) VISIBLE,
  CONSTRAINT `fk_product_price_history_products1`
    FOREIGN KEY (`product_id`)
    REFERENCES `ecommerce_marketplace`.`products` (`product_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Historical record of product prices. Current price has valid_to = NULL.';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`inventory`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`inventory` (
  `inventory_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `product_id` INT UNSIGNED NOT NULL,
  `quantity` INT NOT NULL DEFAULT 0,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`inventory_id`),
  INDEX `fk_inventory_products1_idx` (`product_id` ASC) VISIBLE,
  UNIQUE INDEX `product_id_UNIQUE` (`product_id` ASC) VISIBLE,
  CONSTRAINT `fk_inventory_products1`
    FOREIGN KEY (`product_id`)
    REFERENCES `ecommerce_marketplace`.`products` (`product_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Current stock quantity per product. One record per product.';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`orders`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`orders` (
  `order_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `buyer_id` INT UNSIGNED NOT NULL,
  `address_id` INT UNSIGNED NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `total_amount` DECIMAL(10,2) NOT NULL,
  PRIMARY KEY (`order_id`),
  INDEX `fk_orders_users1_idx` (`buyer_id` ASC) VISIBLE,
  INDEX `fk_orders_addresses1_idx` (`address_id` ASC) VISIBLE,
  CONSTRAINT `fk_orders_users1`
    FOREIGN KEY (`buyer_id`)
    REFERENCES `ecommerce_marketplace`.`users` (`user_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION,
  CONSTRAINT `fk_orders_addresses1`
    FOREIGN KEY (`address_id`)
    REFERENCES `ecommerce_marketplace`.`addresses` (`address_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Purchase orders placed by buyers. Status changes are tracked separately.';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`order_status_history`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`order_status_history` (
  `status_history_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `order_id` INT UNSIGNED NOT NULL,
  `status` VARCHAR(50) NOT NULL,
  `changed_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `note` TEXT NULL,
  PRIMARY KEY (`status_history_id`),
  INDEX `fk_order_status_history_orders1_idx` (`order_id` ASC) VISIBLE,
  CONSTRAINT `fk_order_status_history_orders1`
    FOREIGN KEY (`order_id`)
    REFERENCES `ecommerce_marketplace`.`orders` (`order_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Append-only log of order status changes. Previous states are never overwritten.';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`order_items`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`order_items` (
  `order_item_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `order_id` INT UNSIGNED NOT NULL,
  `product_id` INT UNSIGNED NOT NULL,
  `quantity` INT NOT NULL,
  `unit_price` DECIMAL(10,2) NOT NULL,
  PRIMARY KEY (`order_item_id`),
  INDEX `fk_order_items_products1_idx` (`product_id` ASC) VISIBLE,
  INDEX `fk_order_items_orders1_idx` (`order_id` ASC) VISIBLE,
  CONSTRAINT `fk_order_items_products1`
    FOREIGN KEY (`product_id`)
    REFERENCES `ecommerce_marketplace`.`products` (`product_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION,
  CONSTRAINT `fk_order_items_orders1`
    FOREIGN KEY (`order_id`)
    REFERENCES `ecommerce_marketplace`.`orders` (`order_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Individual line items within an order. Unit price is fixed at purchase time.';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`payments`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`payments` (
  `payment_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `order_id` INT UNSIGNED NOT NULL,
  `amount` DECIMAL(10,2) NOT NULL,
  `method` VARCHAR(50) NOT NULL,
  `status` VARCHAR(50) NOT NULL,
  `paid_at` TIMESTAMP NULL,
  PRIMARY KEY (`payment_id`),
  INDEX `fk_payments_orders1_idx` (`order_id` ASC) VISIBLE,
  UNIQUE INDEX `order_id_UNIQUE` (`order_id` ASC) VISIBLE,
  CONSTRAINT `fk_payments_orders1`
    FOREIGN KEY (`order_id`)
    REFERENCES `ecommerce_marketplace`.`orders` (`order_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Payment record for an order. One payment per order (1:1).';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`delivery`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`delivery` (
  `delivery_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `order_id` INT UNSIGNED NOT NULL,
  `tracking_number` VARCHAR(100) NULL,
  `carrier` VARCHAR(100) NULL,
  `estimated_delivery` DATE NULL,
  `actual_delivery` DATE NULL,
  PRIMARY KEY (`delivery_id`),
  UNIQUE INDEX `tracking_number_UNIQUE` (`tracking_number` ASC) VISIBLE,
  INDEX `fk_delivery_orders1_idx` (`order_id` ASC) VISIBLE,
  UNIQUE INDEX `order_id_UNIQUE` (`order_id` ASC) VISIBLE,
  CONSTRAINT `fk_delivery_orders1`
    FOREIGN KEY (`order_id`)
    REFERENCES `ecommerce_marketplace`.`orders` (`order_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Delivery details for an order. One delivery per order (1:1).';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`discounts`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`discounts` (
  `discount_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `code` VARCHAR(50) NOT NULL,
  `discount_type` VARCHAR(50) NOT NULL,
  `value` DECIMAL(10,2) NOT NULL,
  `valid_from` DATE NOT NULL,
  `valid_to` DATE NOT NULL,
  `max_uses` INT NULL,
  PRIMARY KEY (`discount_id`),
  UNIQUE INDEX `code_UNIQUE` (`code` ASC) VISIBLE)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Discount codes with type, value and validity period.';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`order_discounts`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`order_discounts` (
  `order_id` INT UNSIGNED NOT NULL,
  `discount_id` INT UNSIGNED NOT NULL,
  `applied_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`order_id`, `discount_id`),
  INDEX `fk_order_discounts_orders1_idx` (`order_id` ASC) VISIBLE,
  INDEX `fk_order_discounts_discounts1_idx` (`discount_id` ASC) VISIBLE,
  CONSTRAINT `fk_order_discounts_orders1`
    FOREIGN KEY (`order_id`)
    REFERENCES `ecommerce_marketplace`.`orders` (`order_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION,
  CONSTRAINT `fk_order_discounts_discounts1`
    FOREIGN KEY (`discount_id`)
    REFERENCES `ecommerce_marketplace`.`discounts` (`discount_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Junction table linking orders and discounts (M:M relationship).';


-- -----------------------------------------------------
-- Table `ecommerce_marketplace`.`reviews`
-- -----------------------------------------------------
CREATE TABLE IF NOT EXISTS `ecommerce_marketplace`.`reviews` (
  `review_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `product_id` INT UNSIGNED NOT NULL,
  `buyer_id` INT UNSIGNED NOT NULL,
  `rating` SMALLINT NOT NULL DEFAULT 1,
  `comment` TEXT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`review_id`),
  INDEX `fk_reviews_users1_idx` (`buyer_id` ASC) VISIBLE,
  INDEX `fk_reviews_products1_idx` (`product_id` ASC) VISIBLE,
  CONSTRAINT `fk_reviews_users1`
    FOREIGN KEY (`buyer_id`)
    REFERENCES `ecommerce_marketplace`.`users` (`user_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION,
  CONSTRAINT `fk_reviews_products1`
    FOREIGN KEY (`product_id`)
    REFERENCES `ecommerce_marketplace`.`products` (`product_id`)
    ON DELETE NO ACTION
    ON UPDATE NO ACTION)
ENGINE = InnoDB
DEFAULT CHARACTER SET = utf8
COMMENT = 'Buyer reviews and ratings for purchased products.';


SET SQL_MODE=@OLD_SQL_MODE;
SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS;
SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS;
